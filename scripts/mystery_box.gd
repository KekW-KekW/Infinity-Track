extends StaticBody3D
## Floating box of the Warp Pipe car's side-scrolling course (mario_car_1). Original design: a navy data cache with a pulsing chip
## glyph (gives Data Chips) and a magenta overdrive box with scrolling chevrons (gives the car's speed boost).
## It is solid and breaks ONLY when Space Nomad jumps up into its underside. It is not a blade target, so slashes never break it.
## `kind`, `player` and the tunables are pushed in by the car before add_child.

signal broken(box: Node3D)
## Emitted just before the box breaks from a hit from below (the car hands out the speed boost on this).
signal bumped(box: Node3D)

const DataChips := preload("res://scripts/data_chips.gd")
const Art := preload("res://scripts/warp_pipe_art.gd")
const SIZE := 1.0

## "chips" = data cache, "speed" = overdrive box.
var kind: String = "chips"
var alive: bool = true
var player: Node3D = null
var min_chips: int = 2
var max_chips: int = 5
## Collider thickness across the lane, and where the face art sits (x, toward the side camera).
var depth: float = 5.0
var face_x: float = -0.42
## Seconds per art frame.
var frame_time: float = 0.28
## How far under the box (m) a rising head still counts as a hit.
var bump_reach: float = 0.14

var _time: float = 0.0
var _face: MeshInstance3D
var _mat: StandardMaterial3D
var _frames: Array[Texture2D] = []
var _frame: int = -1

func _ready() -> void:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(depth, SIZE, SIZE)
	cs.shape = shape
	add_child(cs)
	if kind == "speed":
		for i in 3:
			_frames.append(Art.speed_box(i))
	else:
		_frames.append(Art.cache_box(0))
		_frames.append(Art.cache_box(1))
	_face = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(SIZE, SIZE)
	_face.mesh = qm
	_mat = Art.mat(_frames[0], false)
	_face.material_override = _mat
	_face.rotation.y = PI * 0.5
	_face.position = Vector3(face_x, 0.0, 0.0)
	_face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_face)
	_time = randf() * 2.0

func _physics_process(delta: float) -> void:
	if not alive:
		return
	_time += delta
	var f := int(_time / maxf(frame_time, 0.05)) % _frames.size()
	if kind != "speed": # the cache glyph mostly rests, with a short pulse
		f = 1 if fmod(_time, 1.6) > 1.3 else 0
	if f != _frame:
		_frame = f
		_mat.albedo_texture = _frames[f]
	if player == null or not is_instance_valid(player):
		return
	var body := player as CharacterBody3D
	if body == null:
		return
	# Hit from below: the head (1.8 m above the feet) reaches the underside while rising, lined up under the box.
	var pp := body.global_position
	if absf(pp.z - global_position.z) > SIZE * 0.5 + 0.3:
		return
	var gap := (global_position.y - SIZE * 0.5) - (pp.y + 1.8)
	if gap < -0.3 or gap > bump_reach:
		return
	if body.is_on_ceiling() or body.velocity.y > 0.5:
		bump()

## Breaks the box as if it was hit from below.
func bump() -> void:
	if not alive:
		return
	alive = false
	bumped.emit(self)
	var parent := get_parent()
	if kind != "speed":
		var n := randi_range(mini(min_chips, max_chips), maxi(min_chips, max_chips))
		for i in n:
			var chip := Node3D.new()
			chip.set_script(load(DataChips.PICKUP_SCRIPT_PATH))
			chip.set("magnet_radius", DataChips.chip_magnet_radius)
			chip.set("is_magenta", i % 2 == 1)
			chip.position = global_position + Vector3(0.0, SIZE * 0.5, 0.0)
			parent.add_child(chip)
			# stay on the course plane: up and a little along the line
			chip.set("burst_velocity", Vector3(0.0, randf_range(3.4, 5.2), randf_range(-1.6, 1.6)))
	_shards(parent)
	broken.emit(self)
	queue_free()

## Square pixel shards in the box's own colours.
func _shards(parent: Node) -> void:
	var cols := [Color(0.25, 0.95, 1.0), Color(0.10, 0.13, 0.25), Color(0.94, 0.97, 1.0)]
	if kind == "speed":
		cols = [Color(1.0, 0.27, 0.75), Color(1.0, 0.86, 0.26), Color(0.22, 0.14, 0.38)]
	for ci in cols.size():
		var p := CPUParticles3D.new()
		p.emitting = false
		p.one_shot = true
		p.explosiveness = 1.0
		p.amount = 8
		p.lifetime = 0.7
		p.direction = Vector3.UP
		p.spread = 70.0
		p.initial_velocity_min = 3.0
		p.initial_velocity_max = 6.5
		p.gravity = Vector3(0.0, -18.0, 0.0)
		var qm := QuadMesh.new()
		qm.size = Vector2(0.1875, 0.1875)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = cols[ci]
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		qm.material = m
		p.mesh = qm
		parent.add_child(p)
		p.global_position = global_position
		p.emitting = true
		p.get_tree().create_timer(1.2).timeout.connect(p.queue_free)
