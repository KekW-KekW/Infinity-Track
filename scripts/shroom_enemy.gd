extends "res://scripts/car_enemy_base.gd"
## Rail Crawler (node name enemy_shroom_walker) -- the ground walker of the Warp Pipe car's side-scrolling course (mario_car_1).
## Reworked from the old Shroom Walker into an original design: a squat dark-green maintenance drone with a glowing visor and three
## piston legs, drawn as two frames of pixel art (warp_pipe_art.gd) on a panel that faces the side camera.
## It patrols a stretch of ground along the course, turns at the ends of its patrol and toward Space Nomad when they come close, and
## hurts on touch (short cooldown). The Laser Light Blade kills it; it drops Data Chips through the shared DataChips system.
## Everything is pushed in by the car before add_child. Element: Earth.

const Art := preload("res://scripts/warp_pipe_art.gd")

var move_speed: float = 2.2
## +1 walks down the line (toward the EXIT, world -z), -1 walks back.
var march_dir: float = -1.0
## Patrol limits as world z (min, max).
var patrol_z_min: float = -10.0
var patrol_z_max: float = 10.0
## Within this distance (m) and on the same level it turns to walk at the player.
var notice_range: float = 5.0
## Sprite size in metres and where the panel sits across the lane (x, toward the camera).
var sprite_size: Vector2 = Vector2(1.25, 1.0)
var face_x: float = 0.45
## Metres walked per leg frame.
var step_length: float = 0.35
var touch_cooldown: float = 1.0

var _touch_cd: float = 0.0
var _walked: float = 0.0
var _sprite: MeshInstance3D
var _sprite_mat: StandardMaterial3D
var _frames: Array[Texture2D] = []
var _frame: int = -1

func _ready() -> void:
	model_path = "" # always the pixel-art panel
	spark_color = Color(0.5, 2.0, 0.9)
	_hit_offset = Vector3(0.0, sprite_size.y * 0.5, 0.0)
	body_radius = 0.5
	body_height = sprite_size.y
	hp = maxf(hp, 1.0)
	_walked = randf() * 2.0
	bounds = Rect2(position.x, patrol_z_min, 0.0, patrol_z_max - patrol_z_min)
	super._ready()

func _build_placeholder() -> void:
	_frames = [Art.walker(0), Art.walker(1)]
	_sprite = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = sprite_size
	_sprite.mesh = qm
	_sprite_mat = Art.mat(_frames[0], true)
	_sprite.material_override = _sprite_mat
	_sprite.rotation.y = PI * 0.5
	_sprite.position = Vector3(face_x, sprite_size.y * 0.5, 0.0)
	_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rig.add_child(_sprite)

## The panel is unshaded, so a hit flashes it by over-brightening its colour instead of the base class's emission flash.
func _apply_flash(v: float) -> void:
	if _sprite_mat != null:
		_sprite_mat.albedo_color = Color(1.0, 1.0, 1.0).lerp(Color(4.0, 4.0, 4.0), v)

func _update_enemy(delta: float) -> void:
	_touch_cd = maxf(_touch_cd - delta, 0.0)
	var pp := _player_pos()
	var dz := pp.z - global_position.z
	var level := absf(pp.y - global_position.y) < 1.2
	if _targetable() and level and absf(dz) <= notice_range and absf(dz) > 0.3:
		march_dir = 1.0 if dz < 0.0 else -1.0
	var step := move_speed * delta
	position.z -= march_dir * step
	if position.z <= patrol_z_min:
		position.z = patrol_z_min
		march_dir = -1.0
	elif position.z >= patrol_z_max:
		position.z = patrol_z_max
		march_dir = 1.0
	_clamp_field()
	_walked += step
	var f := int(_walked / maxf(step_length, 0.05)) % 2
	if f != _frame:
		_frame = f
		_sprite_mat.albedo_texture = _frames[f]
	if _sprite != null:
		_sprite.scale.x = 1.0 if march_dir > 0.0 else -1.0 # the art faces down the line
		_sprite.position.y = sprite_size.y * 0.5 + (0.0625 if f == 1 else 0.0)
	if _touch_cd <= 0.0 and _targetable():
		var dy := pp.y - global_position.y
		if absf(dz) < 0.9 and dy > -1.7 and dy < sprite_size.y * 0.9:
			_touch_cd = touch_cooldown
			hit_player.emit(self)
