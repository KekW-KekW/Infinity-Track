extends Node

const PlayerOvercharge := preload("res://scripts/player_overcharge.gd")
const PlayerHealth := preload("res://scripts/player_health.gd")
const CheatState := preload("res://scripts/cheats.gd")
const StimPacks := preload("res://scripts/stim_packs.gd")
## Swimming controller for flooded cars (ocean_car_1). Drop it next to the Player node.
## It reuses player.gd for WASD + mouse look + weapon + animations, and adds the vertical axis:
##   Space = ascend, Ctrl = descend, W/S also follow the camera pitch (look down + W = dive).
## Gravity is zeroed and horizontal acceleration lowered (water drag); idle swimmers gently bob.

@export var player_path: NodePath = NodePath("../Player")
## Top swim speed in m/s (the player walks at 6.5).
@export var swim_speed: float = 4.6
## Amplitude (m/s) of the gentle idle float/bob. 0 = dead-still hovering.
@export var swim_buoyancy: float = 0.35
@export_group("Water Feel")
## Horizontal acceleration while swimming (lower = more drag / glide).
@export var swim_acceleration: float = 5.5
## How quickly vertical speed follows its target (per second).
@export var vertical_response: float = 4.0

var _player: CharacterBody3D
var _t: float = 0.0
var _enabled: bool = true
var _tilt: float = 0.0
var _visual: Node3D
## Pitch (degrees) the body leans forward while swimming (90 = fully horizontal, superman pose).
@export var swim_lean_degrees: float = 70.0
const BODY_CENTER_HEIGHT := 0.9

func _ready() -> void:
	_player = get_node_or_null(player_path) as CharacterBody3D
	if _player == null:
		set_physics_process(false)
		return
	_player.set("gravity", 0.0)
	_player.set("jump_enabled", false)
	_player.set("acceleration", swim_acceleration)
	_player.set("move_speed", swim_speed)
	_player.set("jump_anim", &"") # no falling pose while floating
	_visual = _player.get_node_or_null("Visual") as Node3D

func set_swimming(on: bool) -> void:
	_enabled = on

## The model has no swim clip, so pose it: lean the whole body forward (horizontal while stroking, a slight
## float lean when idle) and re-centre it over the collider so it visibly swims instead of walking upright.
func _update_swim_pose(delta: float, moving: bool, vert: float) -> void:
	if _visual == null or PlayerHealth.is_dead:
		return
	var target := deg_to_rad(swim_lean_degrees) if moving else deg_to_rad(18.0)
	target += clampf(-vert, -1.0, 1.0) * deg_to_rad(12.0)
	_tilt = lerpf(_tilt, target, 1.0 - exp(-6.0 * delta))
	_visual.rotation.x = _tilt
	var off := Vector3(0.0, BODY_CENTER_HEIGHT * (1.0 - cos(_tilt)), -BODY_CENTER_HEIGHT * sin(_tilt))
	_visual.position = Basis(Vector3.UP, _visual.rotation.y) * off

func _physics_process(delta: float) -> void:
	if _player == null or not _enabled:
		return
	if not bool(_player.get("controls_enabled")) or bool(_player.get("is_sitting")) or bool(_player.get("inventory_open")):
		_player.velocity.y = move_toward(_player.velocity.y, 0.0, 6.0 * delta)
		return
	_t += delta
	var pivot := _player.get_node_or_null("CameraPivot") as Node3D
	var pitch := pivot.rotation.x if pivot != null else 0.0
	var fwd := 0.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		fwd += 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		fwd -= 1.0
	var vert := 0.0
	if Input.is_physical_key_pressed(KEY_SPACE):
		vert += 1.0
	if Input.is_physical_key_pressed(KEY_CTRL):
		vert -= 1.0

	var moving := fwd != 0.0 or vert != 0.0 or Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_LEFT) or Input.is_physical_key_pressed(KEY_RIGHT)
	# OVER CHARGE: swimming drains slowly, Left Shift boosts (faster, drains faster).
	var boost := moving and Input.is_physical_key_pressed(KEY_SHIFT) and PlayerOvercharge.can_boost() and not StimPacks.blocks_sprint()
	if boost: # plain swimming is free so Over Charge can regenerate; only the Shift boost drains
		PlayerOvercharge.drain(PlayerOvercharge.sprint_drain_rate * delta)
	var speed := swim_speed * (PlayerOvercharge.sprint_speed_multiplier if boost else 1.0)
	var vertical_speed := speed * CheatState.speed_mult() # Speed cheat: dive / surface faster too (horizontal is scaled in player.gd)
	var anim := _player.get("anim_player") as AnimationPlayer
	if anim != null:
		# No dedicated swim clip on the model: reuse sprint_loop as a slow stroke (faster when boosting).
		var acting := Time.get_ticks_msec() < int(_player.get("action_clip_until_msec"))
		anim.speed_scale = 1.0 if (acting or not moving) else (1.0 if boost else 0.55)
	_update_swim_pose(delta, moving, vert)
	# Keep total speed near swim speed when diving diagonally.
	_player.set("move_speed", speed * lerpf(1.0, maxf(cos(pitch), 0.35), absf(fwd)))
	_player.set("acceleration", swim_acceleration)

	# Camera pitch is negative when looking down, so W while looking down dives (negative y).
	var target := vert * vertical_speed * 0.8 + fwd * sin(pitch) * vertical_speed
	if vert == 0.0 and fwd == 0.0:
		target = swim_buoyancy * sin(_t * 1.3)
	_player.velocity.y = lerpf(_player.velocity.y, target, 1.0 - exp(-vertical_response * delta))
