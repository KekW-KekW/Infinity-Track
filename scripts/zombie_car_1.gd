extends "res://scripts/car_base.gd"
## Zombie Car (zombie_car_1). Original grim-cyberpunk theme: a quarantined passenger car, flickering sickly-green strip lights,
## overturned seats and barricades (cover), toxic slime pools and a "BIOHAZARD // SEALED" sign. Infected passengers rise: Shamblers
## (enemy_zombie_shambler, slow), Runners (enemy_zombie_runner, fast and fragile, lunge) and a Brute (enemy_zombie_brute, tanky, heavy slam).
## Defeat every zombie to unlock EXIT. Car element: Earth (zombies are Earth; the Fire blade deals 1.5x to them).
## Tune from the Inspector: zombie_hp, zombie_shambler_count, zombie_runner_count, zombie_brute_count, zombie_move_speed,
## runner_hp_multiplier, brute_hp_multiplier, zombie_element.
## Optional model files (front +Z, feet at y=0): res://assets/enemies/zombie_shambler.glb, zombie_runner.glb, zombie_brute.glb

const ZombieScript := preload("res://scripts/zombie_enemy.gd")

const SHAMBLER_SPOTS := [Vector3(-3.0, 0.0, 4.0), Vector3(3.2, 0.0, -2.0), Vector3(-3.2, 0.0, -9.0), Vector3(3.0, 0.0, -14.0), Vector3(-2.0, 0.0, 9.0), Vector3(1.0, 0.0, -18.0)]
const RUNNER_SPOTS := [Vector3(2.0, 0.0, -6.0), Vector3(-2.5, 0.0, -12.0), Vector3(0.0, 0.0, -20.0)]
const BRUTE_SPOTS := [Vector3(0.0, 0.0, -22.0), Vector3(-1.5, 0.0, -15.0)]

@export_group("Zombies")
## Hit points of a Shambler (blade_damage 1.0 per slash; Fire blade vs Earth = x1.5).
@export var zombie_hp: float = 3.0
@export var runner_hp_multiplier: float = 0.6
@export var brute_hp_multiplier: float = 4.0
@export_range(0, 6) var zombie_shambler_count: int = 5
@export_range(0, 3) var zombie_runner_count: int = 2
@export_range(0, 2) var zombie_brute_count: int = 1
## Shambler walk speed (Runners are faster, the Brute slower).
@export var zombie_move_speed: float = 1.7
@export_enum("Fire", "Water", "Earth") var zombie_element: String = "Earth"

var strip_lights: Array[OmniLight3D] = []
var spore_motes: Array[MeshInstance3D] = []

func _init() -> void:
	car_element = "Earth"
	car_display_name = "ZOMBIE CAR"

func _init_theme() -> void:
	car_title = "ZOMBIE"
	accent = Color(0.5, 2.2, 0.4)
	sky_top = Color(0.02, 0.05, 0.03)
	sky_horizon = Color(0.08, 0.14, 0.08)
	fog_color = Color(0.08, 0.14, 0.09)
	fog_density = 0.04
	light_color = Color(0.5, 0.8, 0.5)
	light_energy = 0.15
	ambient_energy = 0.3
	wall_color = Color(0.17, 0.2, 0.18)
	floor_color = Color(0.08, 0.1, 0.09)
	hit_text_color = Color(0.6, 1.0, 0.4)

func _start_prompt() -> String:
	return "INFECTED PASSENGERS // CLEAR THE CAR"

func _counter_text() -> String:
	return "EXIT LOCKED // INFECTED LEFT %d" % _mobs_left()

func _build_world() -> void:
	_build_shell(true)
	var metal := _std(Color(0.14, 0.15, 0.16), 0.5, 0.8)
	var seat := _std(Color(0.18, 0.1, 0.1), 0.9, 0.0)
	var slime := _glow(Color(0.4, 1.6, 0.3), Color(0.1, 0.3, 0.08), 0.8)
	var blood := _std(Color(0.22, 0.03, 0.03), 0.7, 0.0)
	# Rows of seats along both walls, some overturned.
	var z := 12.0
	var idx := 0
	while z > Z_MIN + 3.0:
		for side in [-1.0, 1.0]:
			var s: float = side
			var sx := s * (CORRIDOR_HALF_WIDTH - 1.2)
			if (idx + int(s)) % 3 == 0:
				var tipped := _add_box(world_root, Vector3(sx, 0.4, z), Vector3(1.0, 0.8, 1.2), seat, false)
				tipped.rotation.z = s * 1.2
			else:
				_add_box(world_root, Vector3(sx, 0.4, z), Vector3(1.0, 0.8, 1.2), seat, false)
				_add_box(world_root, Vector3(sx + s * 0.4, 0.95, z), Vector3(0.2, 0.9, 1.2), seat, false)
			if idx % 2 == 0:
				_add_box(world_root, Vector3(s * (CORRIDOR_HALF_WIDTH - 0.06), 3.0, z), Vector3(0.1, 0.9, 2.0), _std(Color(0.02, 0.05, 0.02), 0.3, 0.0), false) # dark window
		# Flickering green strip light.
		var l := _add_light(world_root, Vector3(0.0, WALL_H - 0.6, z - 2.0), Color(0.5, 1.0, 0.45), 1.2, 11.0)
		strip_lights.append(l)
		_add_box(world_root, Vector3(0.0, WALL_H - 0.15, z - 2.0), Vector3(3.0, 0.1, 0.25), _neon(Color(0.4, 1.8, 0.4)), false)
		z -= 6.5
		idx += 1
	# Slime / blood pools on the floor.
	for p in [Vector3(-3.0, 0.0, 3.0), Vector3(4.0, 0.0, -5.0), Vector3(-1.5, 0.0, -11.0), Vector3(2.5, 0.0, -17.0)]:
		var pv := _pv(p)
		_add_cyl(world_root, Vector3(pv.x, 0.012, pv.z), 1.4, 0.02, slime, false)
		_add_cyl(world_root, Vector3(pv.x + 1.8, 0.011, pv.z + 0.8), 0.9, 0.02, blood, false)
	# Barricade cover in the room (solid).
	for pp in [Vector3(-2.6, 0.0, 6.5), Vector3(2.8, 0.0, 0.0), Vector3(-2.8, 0.0, -6.5), Vector3(2.4, 0.0, -12.5), Vector3(-2.4, 0.0, -17.5)]:
		var bp := _pv(pp)
		_add_box(world_root, bp + Vector3(0.0, 0.6, 0.0), Vector3(2.4, 1.2, 0.5), metal, true).rotation.y = randf_range(-0.4, 0.4)
	# Sealed sign at the far end.
	_add_label3d(world_root, "BIOHAZARD // SEALED", Vector3(0.0, 4.6, Z_MIN + 0.4), Color(0.5, 2.0, 0.4), 120, 0.012)
	# Drifting spore motes.
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(0.4, 0.9, 0.3, 0.05)
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in 6:
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(14.0, 1.8)
		q.mesh = qm
		q.material_override = sm
		q.rotation.x = -PI * 0.5
		q.position = Vector3(randf_range(-6.0, 6.0), 0.5 + 0.4 * (i % 3), 12.0 - i * 12.0)
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world_root.add_child(q)
		spore_motes.append(q)

func _process_car(_delta: float) -> void:
	for i in strip_lights.size():
		var flick := 1.0 if fmod(pulse_time * 3.0 + i * 1.9, 7.0) > 0.4 else 0.2
		strip_lights[i].light_energy = (1.1 + 0.2 * sin(pulse_time * 7.0 + i)) * flick
	for i in spore_motes.size():
		spore_motes[i].position.x = sin(pulse_time * 0.12 + i * 1.3) * 6.0

func _post_build() -> void:
	var kinds := [
		[ZombieScript.Kind.SHAMBLER, zombie_shambler_count, SHAMBLER_SPOTS, 1.0, "enemy_zombie_shambler", 1.0],
		[ZombieScript.Kind.RUNNER, zombie_runner_count, RUNNER_SPOTS, runner_hp_multiplier, "enemy_zombie_runner", 1.0],
		[ZombieScript.Kind.BRUTE, zombie_brute_count, BRUTE_SPOTS, brute_hp_multiplier, "enemy_zombie_brute", 1.0],
	]
	for k in kinds:
		var spots: Array = k[2]
		var n := mini(int(k[1]), spots.size())
		for i in n:
			var props := {
				"kind": k[0],
				"hp": maxf(zombie_hp * float(k[3]), 1.0),
				"move_speed": zombie_move_speed,
				"enemy_element": zombie_element,
				"bounds": _enemy_bounds(),
			}
			_spawn_enemy(ZombieScript, props, _pv(spots[i]), PI * 0.4 * i, "%s_%d" % [k[4], i])
