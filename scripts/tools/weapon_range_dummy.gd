extends "res://scripts/car_enemy_base.gd"
## Training drone for the weapon proving range (scenes/tools/weapon_archetypes_preview.tscn). Dev tool, not a game enemy.
## It is a real car_enemy_base enemy (blade_target, take_hit, EnemyBody collision, Data Chips on defeat, element tag), so every
## weapon archetype is tested against exactly what the cars' enemies expose. It never attacks: it faces Space Nomad, takes the
## hit, slides with the knockback and then hovers back to its post so the next swing can be compared with the last.

const Kit := preload("res://scripts/weapon_archetype_models.gd")

## Spot (parent space) the drone returns to after being knocked away.
var post: Vector3 = Vector3.ZERO
var return_speed: float = 1.5
## Seconds it stays where it was knocked before drifting back.
var return_delay: float = 1.6
var ring_color: Color = Color(0.2, 0.9, 1.0)

var _since_hit: float = 99.0
var _lean: float = 0.0

func _build_placeholder() -> void:
	var armor := _mat(Color(0.2, 0.23, 0.29), 0.42, 0.75)
	var plate := _mat(Color(0.5, 0.54, 0.6), 0.3, 0.85)
	var dark := _mat(Color(0.07, 0.08, 0.1), 0.6, 0.3)
	var neon := _mat(ring_color.darkened(0.2), 0.35, 0.0, ring_color, 2.6)
	var eye := _mat(Color(1.0, 0.3, 0.2), 0.3, 0.0, Color(1.0, 0.25, 0.15), 3.0)
	# Hover skirt and lift ring.
	Kit.lat(_rig, [0.0, 0.02, 0.3, 0.02, 0.44, 0.08, 0.44, 0.14, 0.3, 0.22, 0.16, 0.26], armor, 20)
	Kit.tor(_rig, 0.4, 0.022, Vector3(0, 0.05, 0), neon)
	for i in 6:
		var a := TAU * float(i) / 6.0
		Kit.box(_rig, Vector3(0.1, 0.05, 0.16), Vector3(cos(a) * 0.37, 0.16, sin(a) * 0.37), plate, Vector3(0, -a + PI * 0.5, 0))
	# Waist servo column.
	Kit.lat(_rig, [0.16, 0.26, 0.11, 0.34, 0.11, 0.52, 0.17, 0.6], dark, 14)
	for y in [0.38, 0.44, 0.5]:
		Kit.tor(_rig, 0.115, 0.014, Vector3(0, y, 0), plate)
	# Faceted torso armor with the element band.
	Kit.lat(_rig, [0.17, 0.6, 0.3, 0.7, 0.35, 0.98, 0.35, 1.06, 0.3, 1.26, 0.18, 1.36], armor, 10)
	Kit.tor(_rig, 0.352, 0.02, Vector3(0, 1.02, 0), neon)
	Kit.lat(_rig, [0.18, 1.36, 0.2, 1.38, 0.2, 1.42, 0.12, 1.44], plate, 10)
	# Chest target: three lit rings on a raised plate (front = +Z).
	Kit.tube(_rig, Vector3(0, 0.98, 0.3), Vector3(0, 0.98, 0.37), 0.2, dark, -1.0, 20)
	for rr in [0.17, 0.11, 0.05]:
		Kit.tor(_rig, rr, 0.012, Vector3(0, 0.98, 0.375), neon, Vector3(0, 0, 1))
	Kit.sph(_rig, 0.028, Vector3(0, 0.98, 0.375), eye)
	# Shoulders, arms and guard plates.
	for sx in [-1.0, 1.0]:
		var s: float = sx
		Kit.sph(_rig, 0.13, Vector3(s * 0.4, 1.22, 0), plate)
		Kit.tube(_rig, Vector3(s * 0.43, 1.18, 0), Vector3(s * 0.5, 0.82, 0.05), 0.06, armor, 0.05)
		Kit.sph(_rig, 0.065, Vector3(s * 0.5, 0.82, 0.05), dark)
		Kit.tube(_rig, Vector3(s * 0.5, 0.82, 0.05), Vector3(s * 0.46, 0.56, 0.16), 0.05, armor, 0.04)
		Kit.box(_rig, Vector3(0.05, 0.34, 0.3), Vector3(s * 0.55, 0.84, 0.12), plate, Vector3(0.2, 0, s * 0.12))
		Kit.box(_rig, Vector3(0.012, 0.26, 0.04), Vector3(s * 0.58, 0.84, 0.13), neon, Vector3(0.2, 0, s * 0.12))
	# Sensor head with a visor slit and antenna.
	Kit.lat(_rig, [0.12, 1.44, 0.17, 1.48, 0.17, 1.6, 0.11, 1.7, 0.0, 1.72], armor, 12)
	Kit.box(_rig, Vector3(0.24, 0.045, 0.06), Vector3(0, 1.56, 0.14), eye)
	Kit.tube(_rig, Vector3(0.1, 1.66, -0.04), Vector3(0.14, 1.92, -0.08), 0.008, plate)
	Kit.sph(_rig, 0.02, Vector3(0.14, 1.93, -0.08), neon)
	_hit_offset = Vector3(0.0, 1.0, 0.0)
	body_radius = 0.42
	body_height = 1.75

func _update_enemy(delta: float) -> void:
	_since_hit += delta
	var to_post := post - position
	to_post.y = 0.0
	if _since_hit > return_delay and to_post.length() > 0.04:
		position += to_post.normalized() * minf(return_speed * delta, to_post.length())
	_face(_flat_to_player(), 4.0, delta)
	_lean = move_toward(_lean, 0.0, delta * 2.6)
	_rig.position.y = 0.07 + sin(_time * 2.2 + post.x) * 0.03
	_rig.rotation.x = -_lean * 0.3

func _on_hit() -> void:
	_since_hit = 0.0
	_lean = 1.0
