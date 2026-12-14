extends "res://scripts/car_base.gd"
## Doom Car (doom_car_1). Original hellish-industrial sci-fi theme (genre only, no copied characters/logos/assets): dark riveted
## gunmetal bulkheads lit crimson, glowing hazard vents and molten sludge channels, aggressive pacing.
## Fire demons: Cinders (enemy_doom_cinder, fast claw fiend with a lunge), Hounds (enemy_doom_hound, very fast charger)
## and Slag Brutes (enemy_doom_brute, tanky, telegraphed ground slam). Defeat every one to unlock the EXIT bulkhead.
## Element: Fire. The player's Fire blade is neutral vs Fire; Water-element damage would deal 1.5x (Elements triangle),
## and Fire deals 1.5x to Earth targets.
## Tune from the Inspector: doom_car_element, doom_enemy_speed, doom_enemy_hp, cinder_count, hound_count, brute_count.

const FiendScript := preload("res://scripts/doom_enemy.gd")

const CINDER_SPOTS := [Vector3(-7.0, 0.0, -8.0), Vector3(7.0, 0.0, -18.0), Vector3(-6.0, 0.0, -30.0), Vector3(8.0, 0.0, -42.0), Vector3(-8.0, 0.0, -54.0)]
const HOUND_SPOTS := [Vector3(3.0, 0.0, -14.0), Vector3(-4.0, 0.0, -36.0), Vector3(4.0, 0.0, -50.0)]
const BRUTE_SPOTS := [Vector3(0.0, 0.0, -62.0), Vector3(0.0, 0.0, -26.0)]
const CRATE_SPOTS := [Vector3(-8.0, 0.0, 2.0), Vector3(8.0, 0.0, -6.0), Vector3(-9.0, 0.0, -22.0), Vector3(9.0, 0.0, -34.0), Vector3(-7.0, 0.0, -46.0), Vector3(7.0, 0.0, -58.0)]

@export_group("Doom Car")
@export_enum("Fire", "Water", "Earth") var doom_car_element: String = "Fire"
## Base speed of Cinders (Hounds are faster, Brutes slower).
@export var doom_enemy_speed: float = 3.0
## Hit points of a Cinder (blade_damage 1.0 per slash).
@export var doom_enemy_hp: float = 3.0
@export var hound_hp_multiplier: float = 0.7
@export var brute_hp_multiplier: float = 4.0
@export_range(0, 5) var cinder_count: int = 4
@export_range(0, 3) var hound_count: int = 2
@export_range(0, 2) var brute_count: int = 1

var vent_lights: Array[OmniLight3D] = []
var sludge_mats: Array[StandardMaterial3D] = []

func _init() -> void:
	car_element = "Fire"
	car_display_name = "ENTERING: DOOM CAR"

func _init_theme() -> void:
	car_element = doom_car_element
	car_title = "DOOM"
	accent = Color(2.4, 0.35, 0.15)
	sky_top = Color(0.08, 0.01, 0.01)
	sky_horizon = Color(0.3, 0.05, 0.03)
	fog_color = Color(0.2, 0.04, 0.03)
	fog_density = 0.03
	light_color = Color(1.0, 0.4, 0.3)
	light_energy = 0.2
	ambient_energy = 0.35
	wall_color = Color(0.14, 0.14, 0.16)
	floor_color = Color(0.07, 0.065, 0.07)
	hit_text_color = Color(1.0, 0.5, 0.25)

func _start_prompt() -> String:
	return "RIP AND TEAR THE FIENDS // BLADE UP"

func _counter_text() -> String:
	return "EXIT BULKHEAD SEALED // FIENDS LEFT %d" % _mobs_left()

func _build_world() -> void:
	_build_shell(true)
	var steel := _std(Color(0.16, 0.16, 0.18), 0.45, 0.85)
	var rivet := _std(Color(0.3, 0.3, 0.33), 0.4, 0.9)
	var hazard := _glow(Color(1.0, 0.4, 0.05), Color(0.6, 0.12, 0.02), 1.2)
	# Molten sludge channels running along the floor.
	for sx in [-5.0, 5.0]:
		var m := _glow(Color(1.6, 0.35, 0.05), Color(0.8, 0.15, 0.02), 1.4)
		sludge_mats.append(m)
		_add_box(world_root, Vector3(sx, 0.01, (Z_MAX + Z_MIN) * 0.5), Vector3(1.2, 0.02, Z_MAX - Z_MIN - 4.0), m, false)
	# Riveted bulkhead ribs on both walls with crimson strip lights and hazard vents.
	var z := 12.0
	var idx := 0
	while z > Z_MIN + 3.0:
		for side in [-1.0, 1.0]:
			var s: float = side
			_add_box(world_root, Vector3(s * (CORRIDOR_HALF_WIDTH - 0.4), WALL_H * 0.5, z), Vector3(0.8, WALL_H, 0.7), steel, false)
			for ry in [1.0, 3.0, 5.0]:
				_add_sphere(world_root, Vector3(s * (CORRIDOR_HALF_WIDTH - 0.8), ry, z + 0.4), 0.07, rivet)
			if idx % 2 == 0:
				_add_box(world_root, Vector3(s * (CORRIDOR_HALF_WIDTH - 0.1), 1.2, z + 3.0), Vector3(0.1, 1.0, 1.6), hazard, false)
				vent_lights.append(_add_light(world_root, Vector3(s * (CORRIDOR_HALF_WIDTH - 1.5), 1.4, z + 3.0), Color(1.0, 0.35, 0.1), 1.3, 8.0))
		_add_box(world_root, Vector3(0.0, WALL_H - 0.15, z - 3.0), Vector3(3.0, 0.08, 0.16), _neon(Color(0.45, 0.05, 0.03)), false)
		_add_light(world_root, Vector3(0.0, WALL_H - 0.8, z - 3.0), Color(1.0, 0.2, 0.15), 1.1, 12.0)
		z -= 7.0
		idx += 1
	# Cover: industrial crates (solid).
	for cp in CRATE_SPOTS:
		_add_box(world_root, cp + Vector3(0.0, 0.8, 0.0), Vector3(2.4, 1.6, 2.0), steel, true)
		_add_box(world_root, cp + Vector3(0.0, 1.62, 0.0), Vector3(2.5, 0.06, 2.1), hazard, false)
	_add_label3d(world_root, "FURNACE // SEALED", Vector3(0.0, 4.6, Z_MIN + 0.4), Color(2.4, 0.4, 0.15), 120, 0.012)

func _process_car(_delta: float) -> void:
	for i in vent_lights.size():
		vent_lights[i].light_energy = 1.3 + 0.7 * sin(pulse_time * 3.0 + i * 1.7)
	for i in sludge_mats.size():
		sludge_mats[i].emission_energy_multiplier = 1.4 + 0.5 * sin(pulse_time * 2.0 + i)

func _post_build() -> void:
	var kinds := [
		[FiendScript.Kind.CINDER, cinder_count, CINDER_SPOTS, 1.0, "enemy_doom_cinder"],
		[FiendScript.Kind.HOUND, hound_count, HOUND_SPOTS, hound_hp_multiplier, "enemy_doom_hound"],
		[FiendScript.Kind.BRUTE, brute_count, BRUTE_SPOTS, brute_hp_multiplier, "enemy_doom_brute"],
	]
	for k in kinds:
		var spots: Array = k[2]
		var n := mini(int(k[1]), spots.size())
		for i in n:
			var props := {
				"kind": k[0],
				"hp": maxf(doom_enemy_hp * float(k[3]), 1.0),
				"move_speed": doom_enemy_speed,
				"enemy_element": doom_car_element,
				"bounds": _enemy_bounds(),
			}
			_spawn_enemy(FiendScript, props, spots[i], PI * 0.4 * i, "%s_%d" % [k[4], i])
