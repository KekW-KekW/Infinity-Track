extends Node
## Train Motion Wobble & Track Clack ("train_car_wobble").
## Drop this node into any train car scene (level_plane_1, jungle_car_1, ...). It shakes ONLY the
## player's SpringArm3D (camera offset + roll) -- never the player body, collider or weapon hitboxes.
## Hub / Main Menu / Character Select simply don't contain this node, so they stay perfectly steady.
##
## Add to a new car:  Node  ->  script = res://scripts/train_car_wobble.gd,  player_path = ../Player
##
## Overlay dampening: any UI (Inventory, Note Reader, ...) can call
##   TrainCarWobble.set_overlay_open("my_overlay_id", true/false)
## The player's own inventory (player.inventory_open) is detected automatically.

class_name TrainCarWobble

const OVERLAY_META := "infinity_train_wobble_overlays"

## Master switch. Set false to zero the effect out smoothly.
@export var wobble_enabled: bool = true
## Overall strength of the continuous sway (1.0 = subtle realism, 3.0+ = heavy turbulence).
@export var sway_intensity: float = 2.5
## Sway speed in cycles per second (low frequency = heavy carriage).
@export var sway_frequency: float = 0.45
## Average seconds between rail-joint "clack-clack" jolts.
@export var rail_bump_interval: float = 2.8
## Strength of the rail-joint double bump (1.0 = subtle, 3.0+ = harsh).
@export var rail_bump_strength: float = 2.5
@export_group("Setup")
## Path to the car's Player node (the one with player.gd).
@export var player_path: NodePath = NodePath("../Player")
## Fraction of the wobble kept while an overlay (Inventory / Note Reader) is open.
@export_range(0.0, 1.0) var overlay_dampen: float = 0.0
## How quickly the effect fades in/out when toggled or dampened (per second).
@export var blend_speed: float = 4.0

# Tuning constants at intensity/strength 1.0.
const ROLL_DEG := 0.55
const LATERAL_M := 0.03
const HEAVE_M := 0.008
const BUMP_HEAVE_M := 0.022
const BUMP_PITCH_DEG := 0.28
const BUMP_GAP := 0.13
const BUMP_DECAY := 14.0

var _arm: Node3D
var _player: Node
var _noise := FastNoiseLite.new()
var _t: float = 0.0
var _amount: float = 0.0
var _next_bump_in: float = 1.5
var _bumps: Array[float] = [] # seconds since each active impulse started

## Static hook for overlays. Safe to call from anywhere, even in scenes without a wobble node.
static func set_overlay_open(source_id: String, open: bool) -> void:
	var d: Dictionary = Engine.get_meta(OVERLAY_META) if Engine.has_meta(OVERLAY_META) else {}
	if open:
		d[source_id] = true
	else:
		d.erase(source_id)
	Engine.set_meta(OVERLAY_META, d)

static func is_any_overlay_open() -> bool:
	if not Engine.has_meta(OVERLAY_META):
		return false
	return not (Engine.get_meta(OVERLAY_META) as Dictionary).is_empty()

func _ready() -> void:
	_noise.noise_type = FastNoiseLite.TYPE_PERLIN
	_noise.frequency = 1.0
	_noise.seed = randi()
	_player = get_node_or_null(player_path)
	if _player != null:
		_arm = _player.get_node_or_null("CameraPivot/SpringArm3D") as Node3D
	if _arm == null:
		set_process(false)

func _exit_tree() -> void:
	_apply(0.0, 0.0, 0.0, 0.0, 0.0)

func _overlay_open() -> bool:
	if is_any_overlay_open():
		return true
	return _player != null and bool(_player.get("inventory_open"))

func _process(delta: float) -> void:
	if _arm == null or not is_instance_valid(_arm):
		return
	var target := 1.0 if wobble_enabled else 0.0
	if _overlay_open():
		target *= overlay_dampen
	_amount = move_toward(_amount, target, blend_speed * delta)
	if _amount <= 0.0001:
		if _t != 0.0:
			_t = 0.0
			_apply(0.0, 0.0, 0.0, 0.0, 0.0)
		return

	_t += delta
	var ph := _t * maxf(sway_frequency, 0.0)
	# Perlin + sine blend for an organic rocking motion.
	var n1 := _noise.get_noise_1d(ph * 2.0)
	var n2 := _noise.get_noise_1d(ph * 2.0 + 100.0)
	var s := sin(ph * TAU)
	var roll := deg_to_rad(ROLL_DEG) * (0.65 * s + 0.55 * n1) * sway_intensity
	var lateral := LATERAL_M * (0.6 * sin(ph * TAU + 0.9) + 0.5 * n2) * sway_intensity
	var heave := HEAVE_M * n2 * sway_intensity

	# Rail-joint clack-clack: two quick, decaying vertical impulses.
	_next_bump_in -= delta
	if _next_bump_in <= 0.0:
		_bumps.append(0.0)
		_bumps.append(-BUMP_GAP)
		_next_bump_in = maxf(rail_bump_interval, 0.2) * randf_range(0.85, 1.15)
	var bump := 0.0
	for i in range(_bumps.size() - 1, -1, -1):
		_bumps[i] += delta
		var age := _bumps[i]
		if age >= 0.0:
			bump += exp(-age * BUMP_DECAY) * sin(age * 38.0)
			if age > 0.8:
				_bumps.remove_at(i)
	var bump_y := BUMP_HEAVE_M * bump * rail_bump_strength
	var bump_pitch := deg_to_rad(BUMP_PITCH_DEG) * bump * rail_bump_strength

	_apply(roll, lateral, heave + bump_y, bump_pitch, _amount)

func _apply(roll: float, lateral: float, vertical: float, pitch: float, amount: float) -> void:
	if _arm == null or not is_instance_valid(_arm):
		return
	# Camera-only offsets: roll about the arm axis keeps the camera in place; position is a local shake.
	_arm.rotation.z = roll * amount
	_arm.rotation.x = pitch * amount
	_arm.position = Vector3(lateral, vertical, 0.0) * amount
