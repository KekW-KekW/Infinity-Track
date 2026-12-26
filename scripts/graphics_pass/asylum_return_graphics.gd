extends Node
## Graphics Pass for the Undead Asylum return visit (asylum_return_car_1, Undead Demon). VISUAL ONLY.
## Added by one line in asylum_car_1._post_build() (return visit only). Uses scripts/graphics_kit/graphics_kit.gd.
const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")

@export_group("Graphics Pass")
@export var graphics_pass_enabled: bool = true
@export_range(0, 3) var graphics_quality_tier: int = 2
@export var enemy_pbr_enabled: bool = true
@export var enemy_rim_strength: float = 0.4
@export var enemy_sss_strength: float = 0.3
@export var enemy_emissive_scale: float = 1.2
@export var enemy_particle_amount: float = 0.4
@export var volumetric_fog_scale: float = 1.0
@export var god_ray_strength: float = 0.7
@export var particle_quality: int = 2
@export var ambient_particle_amount: float = 1.0
@export var bloom_cap_on_telegraphs: float = 0.5
@export var color_grade_strength: float = 0.7
@export var shaft_fog_density: float = 0.004 ## thin volumetric haze so the daylight shows as shafts
@export var rim_color: Color = Color(1.0, 0.55, 0.28)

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
	var env: Environment = null
	for we in car.find_children("*", "WorldEnvironment", false, false):
		env = (we as WorldEnvironment).environment
	var sun: DirectionalLight3D = car.get_node_or_null("Daylight")
	if env != null and GKit.SDK.forward_plus() and int(c["graphics_quality_tier"]) >= 2 and not env.volumetric_fog_enabled:
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = shaft_fog_density
		env.volumetric_fog_albedo = Color(0.78, 0.76, 0.74)
		env.volumetric_fog_length = 60.0
		env.volumetric_fog_anisotropy = 0.55
		env.volumetric_fog_sky_affect = 0.0
	GKit.apply_world(car, c, env, sun, {
		"brightness": 1.0, "contrast": 1.08, "saturation": 0.9,
		"shadow": Color(0.92, 0.92, 1.05), "high": Color(1.08, 1.0, 0.88),
		"fog_mul": 1.0, "god_ray": 1.8, "glow_cap": 5.0,
	})
	if sun != null:
		sun.light_volumetric_fog_energy = maxf(sun.light_volumetric_fog_energy, 1.0)
	var hall = car.get("hall")
	if hall != null:
		GKit.dress_meshes(car, c, hall, PackedStringArray(["Flame", "Torch", "GP", "Sky"]), 80)
	var canal = car.get_node_or_null("UndeadDemonEvent")
	if canal != null:
		GKit.dress_meshes(car, c, canal, PackedStringArray(["DemonCinematics", "BossBar", "boss_", "GP"]), 40)
	GKit.cap_shadowed_lights(c, car)
	var pl = car.get("player")
	if pl is Node3D:
		GKit.ambient_particles(pl, c, {"name": "GPAshDrift", "amount": 80, "extents": Vector3(10, 4, 10), "size": 0.04, "lifetime": 7.0,
			"color": Color(0.85, 0.8, 0.75, 0.3), "additive": false, "velocity": Vector3(0.2, 0.12, 0.05), "turbulence": 0.6, "range": 30.0})
		GKit.ambient_particles(pl, c, {"name": "GPEmbers", "amount": 30, "extents": Vector3(9, 3, 9), "size": 0.03, "lifetime": 5.0,
			"color": Color(1.0, 0.5, 0.2, 0.45), "additive": true, "velocity": Vector3(0.1, 0.45, 0.0), "turbulence": 0.7, "range": 24.0})
	# The Undead Demon is spawned later by the event; dress it when it enters the tree.
	var boss: Node = car.find_child("boss_undead_demon", true, false)
	if boss != null:
		_dress_boss(boss, c)
	else:
		get_tree().node_added.connect(func(n: Node) -> void:
			if String(n.name) == "boss_undead_demon" and n is Node3D:
				_dress_boss(n, c))

func _dress_boss(boss: Node, c: Dictionary) -> void:
	if boss.has_meta("gp_dressed"):
		return
	boss.set_meta("gp_dressed", true)
	GKit.apply_enemy_look(boss as Node3D, c, "enemy_flesh", rim_color, {"kind": "embers", "color": Color(1.0, 0.5, 0.2)})
