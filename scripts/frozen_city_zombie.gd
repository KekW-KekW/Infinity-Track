extends "res://scripts/lost_city_zombie.gd"
## Frozen Lost City zombie (Broken Car): the Lost City's zombies, AI, attacks and chip drops, frozen over. Ice coat and crystals on
## the body, breath and mist, a frosty flash when hit. It walks round the wreckage and keeps off the torn floor by itself.

const Look := preload("res://scripts/frozen_look.gd")
const Floor := preload("res://scripts/broken_car_builder.gd")
const CHILL := Color(0.35, 0.85, 1.0)
const SPIKES := [["Head", Vector3(0.02, 0.17, -0.07), Vector3(-0.5, 0, 0.3), 0.16], ["LeftArm", Vector3(0, 0.02, -0.06), Vector3(-1.1, 0, 0.5), 0.26], ["RightArm", Vector3(0, 0.04, -0.06), Vector3(-1.2, 0, -0.4), 0.21], ["Spine2", Vector3(0.05, 0.08, -0.14), Vector3(-1.9, 0.3, 0), 0.30], ["RightForeArm", Vector3(0, 0.1, -0.05), Vector3(-1.5, 0, 0), 0.17], ["LeftLeg", Vector3(0, 0.05, 0.06), Vector3(1.4, 0, 0), 0.15]]

var tint_strength: float = 0.75
## Solid wreckage to walk round: [centre, radius].
var wreckage: Array = []

var _coat: ShaderMaterial
var _side: float = 1.0
var _breath: Node3D
var _head: Node3D
var _stuck: float = 0.0

func _ready() -> void:
	super._ready()
	spark_color = Look.ICE_SPARK
	_side = 1.0 if randf() < 0.5 else -1.0
	_coat = Look.coat(_rig, tint_strength)
	var skel := MixamoModel.skeleton_of(_rig)
	if skel != null and tint_strength > 0.0:
		var s := 1.0 / maxf(skel.global_transform.basis.get_scale().y, 0.0001)
		for k in SPIKES.size():
			var q: Array = SPIKES[k]
			var b := MixamoModel.bone(skel, q[0])
			if b < 0:
				continue
			var at := BoneAttachment3D.new()
			at.bone_name = skel.get_bone_name(b)
			skel.add_child(at)
			if k == 0:
				_head = at
			Look.add_crystals(at, (q[1] as Vector3) * s, q[2], float(q[3]) * s * (0.7 + 0.4 * tint_strength), k)
	Look.mist(self, Vector3(0, 0.8, 0), 0.5, int(16.0 * tint_strength) + 2)
	_breath = Look.breath(self, Vector3(0, model_height * 0.9, 0.28))

func _animate(running: bool) -> void:
	super._animate(running)
	if _breath != null and _head != null: # keeps to the mouth however it hunches
		_breath.global_position = _head.global_position + global_basis.z.normalized() * 0.16
	if state == State.WINDUP: # the raised claw flares cold instead of toxic
		MixamoModel.glow(_body_mats, CHILL, 0.06 * absf(sin(_t * 14.0)))

func _apply_flash(v: float) -> void:
	super._apply_flash(v * 0.35)
	if _coat != null:
		_coat.set_shader_parameter("flash", v * 0.85)

func _spark_burst(big: bool) -> void:
	super._spark_burst(big)
	Look.burst(get_parent(), get_hit_center(), big)

## Slides round wreckage and along the torn edge; after a second without headway it tries the other way round.
func _clamp_field() -> void:
	var want := position - _last_pos
	want.y = 0.0
	position = Floor.keep_on_floor(position, 0.45, wreckage)
	var got := position - _last_pos
	got.y = 0.0
	if want.length() > 0.0005 and got.length() < want.length() * 0.7:
		position += Vector3(-want.z, 0.0, want.x) * _side
		position = Floor.keep_on_floor(position, 0.45, wreckage)
		_stuck += get_process_delta_time()
		if _stuck > 1.6:
			_stuck = 0.0
			_side = -_side
	position.y = 0.0
	_last_pos = position
