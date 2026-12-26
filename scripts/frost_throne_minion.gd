extends "res://scripts/lost_city_zombie.gd"
## Frost thralls of the Lord of Snow (frost_car_1): the Mixamo zombies of the Lost City (same AI, swipes and Data Chip drops through
## the global DataChips system), sealed in rime and crystals, guarding his throne while he sleeps. They claw up out of the ice of the
## summoning circle (emerge_delay, emerge_time), then hunt Space Nomad. `big` = the Warden: a brute half again as large, tougher and
## harder hitting. Looks come from frozen_look.gd, as on the Broken Car's frozen zombies. The car pushes everything in before add_child.

const Look := preload("res://scripts/frozen_look.gd")
const CHILL := Color(0.35, 0.85, 1.0)
const SPIKES := [["Head", Vector3(0.02, 0.17, -0.07), Vector3(-0.5, 0, 0.3), 0.16], ["LeftArm", Vector3(0, 0.02, -0.06), Vector3(-1.1, 0, 0.5), 0.26], ["RightArm", Vector3(0, 0.04, -0.06), Vector3(-1.2, 0, -0.4), 0.21], ["Spine2", Vector3(0.05, 0.08, -0.14), Vector3(-1.9, 0.3, 0), 0.30], ["RightForeArm", Vector3(0, 0.1, -0.05), Vector3(-1.5, 0, 0), 0.17], ["LeftLeg", Vector3(0, 0.05, 0.06), Vector3(1.4, 0, 0), 0.15]]

var big: bool = false
## Size of the Warden against a normal brute.
var size_mult: float = 1.5
var tint_strength: float = 0.85
var emerge_delay: float = 0.0
var emerge_time: float = 1.4
## Round things to walk around: [Vector2 centre, radius].
var obstacles: Array = []

var _coat: ShaderMaterial
var _breath: Node3D
var _head: Node3D
var _emerge: float = 0.0
var _rise_to: float = 0.0

func _ready() -> void:
	super._ready()
	add_to_group("frost_throne_minion")
	spark_color = Look.ICE_SPARK
	if big:
		_rig.scale *= size_mult
		_hit_offset *= size_mult
		strike_range *= 1.0 + (size_mult - 1.0) * 0.7
	_coat = Look.coat(_rig, tint_strength)
	var skel := MixamoModel.skeleton_of(_rig)
	if skel != null:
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
			Look.add_crystals(at, (q[1] as Vector3) * s, q[2], float(q[3]) * s * (1.0 if not big else 1.25), k)
	var h := model_height * (size_mult if big else 1.0)
	Look.mist(self, Vector3(0, h * 0.45, 0), 0.5 * h / 1.75, 14 if not big else 26)
	_breath = Look.breath(self, Vector3(0, h * 0.9, 0.28))
	_rise_to = position.y
	position.y = _rise_to - h * 1.05
	_emerge = 0.0

func is_emerging() -> bool:
	return _emerge < 1.0

## Body collision (enemy_body.gd): solid but unpushable while clawing up out of the ice.
func _body_pinned() -> bool:
	return is_emerging()

func _update_enemy(delta: float) -> void:
	if is_emerging():
		if emerge_delay > 0.0:
			emerge_delay -= delta
			_animate(false)
			return
		if _emerge == 0.0:
			Look.burst(get_parent(), Vector3(global_position.x, _rise_to + 0.3, global_position.z), true)
		_emerge = minf(_emerge + delta / maxf(emerge_time, 0.05), 1.0)
		var h := model_height * (size_mult if big else 1.0)
		position.y = _rise_to - h * 1.05 * pow(1.0 - _emerge, 2.0)
		if fmod(_emerge, 0.25) < delta / maxf(emerge_time, 0.05):
			Look.burst(get_parent(), Vector3(global_position.x, _rise_to + 0.2, global_position.z), false)
		_face(_flat_to_player(), 3.0, delta)
		_animate(false)
		if _emerge >= 1.0:
			wake(0.0)
		return
	super._update_enemy(delta)

func _can_be_hit() -> bool:
	return not is_emerging() or _emerge > 0.45

func _animate(running: bool) -> void:
	super._animate(running)
	if _breath != null and _head != null:
		_breath.global_position = _head.global_position + global_basis.z.normalized() * 0.16 * (size_mult if big else 1.0)
	if state == State.WINDUP: # the raised claw flares cold instead of toxic
		MixamoModel.glow(_body_mats, CHILL, 0.06 * absf(sin(_t * 14.0)))

func _apply_flash(v: float) -> void:
	super._apply_flash(v * 0.35)
	if _coat != null:
		_coat.set_shader_parameter("flash", v * 0.85)

func _spark_burst(is_big: bool) -> void:
	super._spark_burst(is_big)
	Look.burst(get_parent(), get_hit_center(), is_big)

## Rectangle from the car, then out of the pillars and the throne dais.
func _clamp_field() -> void:
	super._clamp_field()
	var r := 0.45 * (size_mult if big else 1.0)
	for o: Array in obstacles:
		var c: Vector2 = o[0]
		var need := float(o[1]) + r
		var d := Vector2(position.x - c.x, position.z - c.y)
		if d.length() < need:
			var n := d.normalized() if d.length() > 0.01 else Vector2.RIGHT
			position.x = c.x + n.x * need
			position.z = c.y + n.y * need
	_last_pos = position
