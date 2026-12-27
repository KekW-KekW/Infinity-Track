extends Node3D
## Colored Spaceman runner for red_light_car_1. Walks in a straight line toward the finish line while the car says it may.
## "Doomed" runners stop short of the finish line and are shot by the car at a staggered point; the rest cross it alive.
## Not an enemy: it is not in the blade_target group and never hurts the player.

signal finished(runner: Node3D)
signal died(runner: Node3D)

const MODEL_PATH := "res://assets/spaceman_3d/spaceman_combat.glb"

var suit_color: Color = Color.WHITE
var walk_speed: float = 2.2
var finish_z: float = -52.0
## Doomed runners never walk past this z (it sits just short of the finish line).
var stop_z: float = -49.5
var doomed: bool = false
## A doomed runner becomes shootable once its z is at or below this value.
var doom_z: float = 0.0
## Set every frame by the car: true on GREEN LIGHT.
var can_walk: bool = false
## Set by the car just before a doomed runner is shot (it "slips" and keeps moving on red).
var flinching: bool = false
var alive: bool = true
var has_finished: bool = false
var shot_scheduled: bool = false
var shot_at: float = 0.0

var _model: Node3D
var _anim: AnimationPlayer
var _walk_clip: StringName = &""
var _idle_clip: StringName = &""
var _moving: bool = false
var _flinch_t: float = 0.0
var _walk_on_z: float = 0.0

func _ready() -> void:
	_walk_on_z = finish_z - randf_range(3.0, 6.0)
	_build_model()
	_play(_idle_clip, 1.0)

func _build_model() -> void:
	_model = Node3D.new()
	_model.name = "Model"
	_model.rotation.y = PI # the spaceman .glb faces +z; runners march toward -z
	add_child(_model)
	var res = null
	if ResourceLoader.exists(MODEL_PATH):
		res = load(MODEL_PATH)
	var scene := res as PackedScene
	if scene != null:
		var inst := scene.instantiate() as Node3D
		inst.scale = Vector3.ONE * 1.8
		_model.add_child(inst)
		_tint(inst)
		_anim = inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
		_pick_clips()
	else:
		var mi := MeshInstance3D.new()
		var cm := CapsuleMesh.new()
		cm.radius = 0.35
		cm.height = 1.8
		mi.mesh = cm
		mi.position.y = 0.9
		var m := StandardMaterial3D.new()
		m.albedo_color = suit_color
		mi.material_override = m
		_model.add_child(mi)

func _tint(node: Node) -> void:
	var mi := node as MeshInstance3D
	if mi != null and mi.mesh != null:
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i)
			var m: BaseMaterial3D
			if src is BaseMaterial3D:
				m = (src as BaseMaterial3D).duplicate() as BaseMaterial3D
			else:
				m = StandardMaterial3D.new()
			m.albedo_color = suit_color
			m.emission_enabled = true
			m.emission = suit_color
			m.emission_energy_multiplier = 0.18
			mi.set_surface_override_material(i, m)
	for c in node.get_children():
		_tint(c)

func _pick_clips() -> void:
	if _anim == null:
		return
	var run_clip: StringName = &""
	for clip_name in _anim.get_animation_list():
		var lower := String(clip_name).to_lower()
		var clip := _anim.get_animation(clip_name)
		if "walk" in lower and _walk_clip == &"":
			_walk_clip = clip_name
		elif ("sprint" in lower or "run" in lower) and run_clip == &"":
			run_clip = clip_name
		elif (lower == "idle" or "idle" in lower) and _idle_clip == &"":
			_idle_clip = clip_name
		else:
			continue
		if clip != null:
			clip.loop_mode = Animation.LOOP_LINEAR
	if _walk_clip == &"":
		_walk_clip = run_clip

func _play(clip: StringName, speed: float) -> void:
	if _anim == null or clip == &"" or not _anim.has_animation(clip):
		return
	_anim.speed_scale = speed
	if _anim.current_animation != clip:
		_anim.play(clip, 0.2)

func _process(delta: float) -> void:
	if not alive:
		return
	var walking := false
	if has_finished:
		if position.z > _walk_on_z:
			position.z -= walk_speed * delta
			walking = true
	elif can_walk or flinching:
		var spd := walk_speed * (0.55 if (flinching and not can_walk) else 1.0)
		var nz := position.z - spd * delta
		if doomed:
			nz = maxf(nz, stop_z)
		walking = nz < position.z - 0.00001
		position.z = nz
		if not doomed and position.z <= finish_z:
			has_finished = true
			finished.emit(self)
	if walking != _moving:
		_moving = walking
	if _moving:
		_play(_walk_clip, clampf(walk_speed / 2.6, 0.5, 1.6))
	else:
		_play(_idle_clip, 1.0)
	if flinching:
		_flinch_t += delta
		_model.rotation.z = sin(_flinch_t * 26.0) * 0.14
		_model.rotation.x = -0.14
	else:
		_model.rotation.z = 0.0
		_model.rotation.x = 0.0

## Shot: falls over and stays down. The car awards the chip and plays the gunshot.
func die() -> void:
	if not alive:
		return
	alive = false
	flinching = false
	shot_scheduled = false
	set_process(false) # perf: a downed runner has nothing left to update (the fall tween runs on its own)
	if _anim != null:
		_anim.pause()
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_model, "rotation:z", 0.0, 0.1)
	tw.tween_property(_model, "rotation:x", -PI * 0.5, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(_model, "position:y", 0.2, 0.45)
	died.emit(self)
