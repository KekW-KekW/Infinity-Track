extends "res://scripts/car_enemy_base.gd"
## Cyber-pirate crew for the Pirate Map (enemy_pirate): Mixamo characters and clips from assets/pirate/crew/, armed with hand-modelled
## cutlasses, boarding axes and plasma flintlocks. They loaf about (drink, laugh, sit by the fire) until Space Nomad comes close or hits
## one of them, then charge. Blades and axes wind up visibly before they swing; gunners glow at the muzzle and fire one slow bolt.
## Needs from the car (pushed in before add_child): ground / keep_in callables, obstacles, pose, look, role.

enum Role { CUTLASS, AXE, GUNNER }
enum State { IDLE, CHASE, WINDUP, RECOVER, STAGGER, DEAD }

const MixamoModel := preload("res://scripts/mixamo_model.gd")
const Kit := preload("res://scripts/pirate_kit.gd")
const Props := preload("res://scripts/pirate_props.gd")
const DIR := "res://assets/pirate/crew/"
const LOOKS := ["pirate", "survivor", "brute"]
const HEIGHTS := [1.84, 1.80, 2.12]
const RUN_CLIP_SPEED := 4.2
const WALK_CLIP_SPEED := 1.3
const BOLT := Color(0.35, 2.2, 2.6)

var look: int = 0
var role: int = Role.CUTLASS
var wears_hat: bool = false
## Idle clip: idle / drunk / laugh / sit / aim.
var pose: StringName = &"idle"
var move_speed: float = 3.6
var aggro_range: float = 12.0
var shot_damage: float = 9.0
var shot_speed: float = 9.0
var windup_time: float = 0.62
var strike_range: float = 2.3
var recover_time: float = 0.95
## func(x, z) -> float: height of whatever the pirate stands on.
var ground: Callable
## func(pos: Vector3) -> Vector3: nearest allowed spot (island or deck edge).
var keep_in: Callable
## func(from, to) -> Vector3: next point to walk to (deck crew go round by the stairs). Optional.
var route: Callable
## Vector3(x, z, radius) things to walk round; the near ones are picked out once.
var obstacles: Array = []
## Deck crew ride the galleon until they wake up: ship node + their place in ship space.
var ride: Node3D
var ride_pos: Vector3 = Vector3.ZERO
var ride_yaw: float = 0.0

var state: int = State.IDLE
var _anim: AnimationPlayer
var _lib: AnimationLibrary
var _body_mats: Array[StandardMaterial3D] = []
var _near: Array = []
var _struck: bool = false
var _clip: StringName = &""
var _strike_at: float = 0.5
var _stagger_cd: float = 0.0
var _shot_cd: float = 0.0
var _weave: float = 0.0
var _weave_t: float = 0.0
var _bolts: Array = []
var _blocked: float = 0.0
var _muzzle: Node3D
var _flare: MeshInstance3D
static var _gear: Dictionary = {}

func _ready() -> void:
	spark_color = Color(1.9, 1.3, 0.6)
	model_height = HEIGHTS[look % 3]
	_hit_offset = Vector3(0.0, 1.0, 0.0)
	_time = randf() * 5.0
	match role:
		Role.AXE:
			windup_time *= 1.25
			strike_range = 2.5
			recover_time *= 1.15
			contact_damage *= 1.3
		Role.GUNNER:
			strike_range = 13.0
			aggro_range += 3.0
	for o: Vector3 in obstacles:
		if Vector2(o.x - position.x, o.y - position.z).length() < 34.0:
			_near.append(o)
	obstacles = []
	add_to_group("pirate_crew")
	super._ready()

func _attach_model() -> bool:
	var path: String = DIR + LOOKS[look % 3] + ".res"
	if not ResourceLoader.exists(path):
		return false
	_lib = load(path)
	var inst := (load(String(_lib.get_meta("model"))) as PackedScene).instantiate() as Node3D
	_rig.add_child(MixamoModel.fit(inst, model_height))
	for old in inst.find_children("*", "AnimationPlayer", true, false):
		old.free()
	_anim = AnimationPlayer.new()
	inst.add_child(_anim)
	_anim.add_animation_library(&"", _lib)
	_anim.playback_default_blend_time = 0.18
	_body_mats = MixamoModel.own_materials(inst)
	for m in _body_mats:
		_flash_entries.append({"mat": m, "color": Color(0, 0, 0), "energy": 0.0})
	_arm(inst)
	_play(pose)
	_anim.seek(randf() * _anim.current_animation_length, true)
	return true

## No crew files: a plain figure, so the car still works.
func _build_placeholder() -> void:
	var m := _mat(Color(0.35, 0.2, 0.15), 0.8)
	_cyl(_rig, 0.28, 1.4, m, Vector3(0, 0.7, 0), 0.2)
	_sphere(_rig, 0.18, _mat(Color(0.7, 0.5, 0.4), 0.8), Vector3(0, 1.58, 0))

# ---------------------------------------------------------------- gear

static func gear_mesh(id: String, build: Callable) -> ArrayMesh:
	if not _gear.has(id):
		var k := Kit.new()
		build.call(k)
		_gear[id] = k.one_mesh()
	return _gear[id]

## Hangs a mesh on a bone. `t` is where it belongs while the character stands in its rest (T) pose, in metres from its feet.
static func hang(inst: Node3D, bone_name: String, mesh: Mesh, t: Transform3D, from_bone: bool = true) -> Node3D:
	var skel := MixamoModel.skeleton_of(inst)
	var b := MixamoModel.bone(skel, bone_name)
	if b < 0:
		return null
	var holder := inst.get_parent() as Node3D
	var rest := holder.transform * MixamoModel.relative(skel, inst) * skel.get_bone_global_rest(b)
	if from_bone:
		t.origin += rest.origin
	var at := BoneAttachment3D.new()
	at.bone_name = skel.get_bone_name(b)
	skel.add_child(at)
	at.bone_idx = b
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = rest.affine_inverse() * t
	at.add_child(mi)
	return mi

## Seats a hat on the crown; `drop` metres below the top of the skull, `back` metres toward the nape.
static func hat(inst: Node3D, mesh: Mesh, drop: float, back: float = 0.0, tilt: float = -0.10) -> Node3D:
	var skel := MixamoModel.skeleton_of(inst)
	var head := MixamoModel.bone(skel, "Head")
	var top := MixamoModel.bone(skel, "HeadTop_End")
	var holder := inst.get_parent() as Node3D
	var base := holder.transform * MixamoModel.relative(skel, inst)
	var p := (base * skel.get_bone_global_rest(top)).origin if top >= 0 else (base * skel.get_bone_global_rest(head)).origin + Vector3(0, 0.2, 0)
	return hang(inst, "Head", mesh, Transform3D(Basis(Vector3.RIGHT, tilt), p + Vector3(0, -drop, -back)), false)

## Weapon held in a fist: blade up out of the thumb side, edge toward the knuckles. sg = -1 right hand, 1 left hand.
static func fist(sg: float, along: float = 0.085, drop: float = 0.03) -> Transform3D:
	return Transform3D(Basis(Vector3(0, sg, 0), Vector3(0, 0, 1), Vector3(sg, 0, 0)), Vector3(sg * along, -drop, 0.0))

func _arm(inst: Node3D) -> void:
	if look % 3 == 1 and role != Role.AXE:
		hat(inst, gear_mesh("hat_brown", func(k: Kit) -> void: Props.tricorn(k, 0.125, Color(0.16, 0.09, 0.05), &"brass")), 0.10)
	elif look % 3 == 2 and wears_hat:
		hat(inst, gear_mesh("hat_red", func(k: Kit) -> void: Props.tricorn(k, 0.125, Color(0.26, 0.04, 0.04), &"gold")), 0.10)
	match role:
		Role.CUTLASS:
			var edge := &"neon_magenta" if look % 2 == 1 else &"neon_cyan"
			hang(inst, "RightHand", gear_mesh("cutlass_" + edge, func(k: Kit) -> void: Props.cutlass(k, 0.78, edge)), fist(-1.0))
		Role.AXE:
			if look % 3 != 2: # the big fellow's model already carries his own axe
				hang(inst, "RightHand", gear_mesh("axe", func(k: Kit) -> void: Props.axe(k, 0.95)), fist(-1.0))
		Role.GUNNER:
			# The barrel follows the fingers, sights up.
			var t := Transform3D(Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0)), Vector3(-0.09, -0.02, 0.02))
			var gun := hang(inst, "RightHand", gear_mesh("pistol", func(k: Kit) -> void: Props.pistol(k)), t.scaled_local(Vector3.ONE * 1.25))
			if gun != null:
				_muzzle = Node3D.new()
				_muzzle.position = Vector3(0, 0.07, 0.38)
				gun.add_child(_muzzle)
				_flare = MeshInstance3D.new()
				var sm := SphereMesh.new()
				sm.radius = 0.06
				sm.height = 0.12
				_flare.mesh = sm
				_flare.material_override = _neon_mat(BOLT)
				_flare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_flare.visible = false
				_muzzle.add_child(_flare)

# ---------------------------------------------------------------- animation

func _play(clip: StringName, speed: float = 1.0, restart: bool = false) -> void:
	if _anim == null:
		return
	if _clip != clip or restart:
		if restart:
			_anim.stop(true)
		_anim.play(clip)
		_clip = clip
	_anim.speed_scale = speed

func _strike_time(clip: StringName) -> float:
	return float(_lib.get_animation(clip).get_meta("strike", 0.6)) if _lib != null else 0.6

# ---------------------------------------------------------------- brain

func _update_enemy(delta: float) -> void:
	_update_bolts(delta)
	_stagger_cd -= delta
	_shot_cd -= delta
	var to_p := _flat_to_player()
	var dist := to_p.length()
	match state:
		State.IDLE:
			if ride != null:
				global_position = ride.global_transform * ride_pos
				rotation.y = ride.global_rotation.y + ride_yaw
			if _targetable() and dist < aggro_range and absf(_player_pos().y - global_position.y) < 4.5:
				_wake()
		State.CHASE:
			_chase(delta, to_p, dist)
		State.WINDUP:
			_face(to_p, 7.0 if _t < windup_time * 0.75 else 1.5, delta)
			var f := clampf(_t / windup_time, 0.0, 1.0)
			MixamoModel.glow(_body_mats, Color(1.0, 0.25, 0.1) if role != Role.GUNNER else Color(0.1, 0.8, 1.0), 0.05 * f)
			if _flare != null:
				_flare.visible = true
				_flare.scale = Vector3.ONE * (0.4 + 1.4 * f + 0.25 * sin(_t * 40.0))
			if _t >= windup_time:
				_strike(to_p)
				state = State.RECOVER
				_t = 0.0
		State.RECOVER:
			if _t >= recover_time:
				state = State.CHASE
				_t = 0.0
		State.STAGGER:
			if _t >= 0.45:
				state = State.CHASE
				_t = 0.0

func _wake() -> void:
	if state != State.IDLE:
		return
	ride = null
	state = State.CHASE
	_t = 0.0
	_shot_cd = randf_range(0.2, 1.0)
	for c in get_tree().get_nodes_in_group("pirate_crew"): # mates within earshot join in
		if c != self and (c as Node3D).global_position.distance_to(global_position) < 7.0 and int(c.get("state")) == State.IDLE:
			get_tree().create_timer(randf_range(0.15, 0.6)).timeout.connect((c as Node).call.bind("_wake"))

func _chase(delta: float, to_p: Vector3, dist: float) -> void:
	if not _targetable():
		_play(&"idle")
		return
	_face(to_p, 8.0, delta)
	var dir := to_p / maxf(dist, 0.001)
	var move := Vector3.ZERO
	_weave_t -= delta
	if _weave_t <= 0.0:
		_weave_t = randf_range(0.8, 2.0)
		_weave = randf_range(-1.0, 1.0)
	var tangent := Vector3(-dir.z, 0.0, dir.x) * _weave
	if role == Role.GUNNER:
		if dist > 10.0:
			move = dir
		elif dist < 5.0:
			move = -dir * 0.8 + tangent * 0.4
		else:
			move = tangent * 0.5
		if dist < strike_range and _shot_cd <= 0.0:
			_begin(&"shoot", 0.85)
			return
	else:
		if dist <= strike_range * 0.86:
			var reach := absf(_player_pos().y - global_position.y) < 1.7
			if reach and _t > 0.15:
				_begin([&"slash_in", &"slash_out"][randi() % 2] if role == Role.CUTLASS else [&"slash_down", &"slash_wide"][randi() % 2], windup_time)
				return
		if dist > strike_range * 0.86 or absf(_player_pos().y - global_position.y) >= 1.7:
			move = (dir + tangent * 0.35 * smoothstep(3.0, 8.0, dist)).normalized()
			if route.is_valid():
				var next := (route.call(global_position, _player_pos()) as Vector3) - global_position
				next.y = 0.0
				if next.length() > 0.2 and (next - to_p).length() > 0.3:
					move = next.normalized()
					_face(move, 14.0, delta)
	if move.length_squared() > 0.01:
		var sp := move_speed * minf(move.length(), 1.0)
		for c in get_tree().get_nodes_in_group("pirate_crew"): # do not clump
			if c != self:
				var off := global_position - (c as Node3D).global_position
				off.y = 0.0
				if off.length_squared() < 2.0 and off.length_squared() > 0.0001:
					move += off.normalized() * (1.45 - off.length())
		var was := position
		position += move.limit_length(1.0) * sp * delta
		_clamp_field()
		# Held back by the water's edge or a rail: stand and glare instead of running on the spot.
		_blocked = _blocked + delta if Vector2(position.x - was.x, position.z - was.z).length() < sp * delta * 0.3 else maxf(_blocked - delta * 3.0, 0.0)
		if _blocked > 0.35:
			_blocked = minf(_blocked, 0.6)
			_play(&"aim" if role == Role.GUNNER else &"idle")
		elif sp > 2.2:
			_play(&"run_armed" if role == Role.AXE else &"run", sp / RUN_CLIP_SPEED)
		else:
			_play(&"walk", sp / WALK_CLIP_SPEED)
	else:
		_play(&"aim" if role == Role.GUNNER else &"idle")

func _begin(clip: StringName, t: float) -> void:
	state = State.WINDUP
	windup_time = t
	_t = 0.0
	_struck = false
	# Timed so the blade comes round on the frame the damage lands.
	_play(clip, _strike_time(clip) / maxf(t, 0.1), true)

func _strike(to_p: Vector3) -> void:
	MixamoModel.glow(_body_mats, Color.BLACK, 0.0)
	if _anim != null:
		_anim.speed_scale = 1.25
	if role == Role.GUNNER:
		_flare.visible = false
		_shot_cd = randf_range(2.2, 3.4)
		_shoot()
		return
	var fwd := Vector3(sin(rotation.y), 0.0, cos(rotation.y))
	if _targetable() and to_p.length() <= strike_range + 0.35 and (to_p.length() < 1.1 or to_p.normalized().dot(fwd) > 0.25) and absf(_player_pos().y - global_position.y) < 1.7:
		hit_player.emit(self)

## Body collision (enemy_body.gd): posed / riding crew stand their ground until they wake.
func _body_pinned() -> bool:
	return state == State.IDLE

## Stays on the island or deck, walks round solid things and follows the ground.
func _clamp_field() -> void:
	for o: Vector3 in _near:
		var d := Vector2(position.x - o.x, position.z - o.y)
		var r := o.z + 0.42
		if d.length_squared() < r * r:
			var l := maxf(d.length(), 0.001)
			d = d / l if l > 0.002 else Vector2.RIGHT
			position.x = o.x + d.x * r
			position.z = o.y + d.y * r
	if keep_in.is_valid():
		position = keep_in.call(position)
	if ground.is_valid():
		position.y = lerpf(position.y, float(ground.call(position.x, position.z)), 0.35)

func _on_hit() -> void:
	if state == State.IDLE:
		_wake()
	if hp > 0.0 and _stagger_cd <= 0.0 and state != State.WINDUP:
		state = State.STAGGER
		_t = 0.0
		_stagger_cd = 1.6
		_play(&"hit", 2.4, true)

func reset_to_idle() -> void:
	super.reset_to_idle()
	if state != State.IDLE:
		state = State.CHASE

func _die() -> void:
	alive = false
	state = State.DEAD
	remove_from_group("blade_target")
	remove_from_group("pirate_crew")
	for b: Dictionary in _bolts:
		if is_instance_valid(b["node"]):
			(b["node"] as Node).queue_free()
	_bolts.clear()
	if _flare != null:
		_flare.visible = false
	MixamoModel.glow(_body_mats, Color.BLACK, 0.0)
	_spark_burst(true)
	DataChips.on_enemy_defeated(self)
	defeated.emit(self)
	var tw := create_tween()
	if _anim == null:
		tw.tween_property(self, "scale", Vector3.ONE * 0.05, 0.22)
	else:
		var clip := &"die_back" if randf() < 0.5 else &"die"
		_play(clip, 1.35, true)
		tw.tween_interval(_lib.get_animation(clip).length / 1.35 + 0.9)
		tw.tween_property(_rig, "position:y", -0.9, 0.9).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)

# ---------------------------------------------------------------- plasma bolt

func _shoot() -> void:
	if not _targetable() or get_parent() == null:
		return
	var from := _muzzle.global_position if _muzzle != null else global_position + Vector3(0, 1.4, 0)
	var dir := (_player_pos() + Vector3(0, 1.0, 0) - from).normalized()
	var n := Node3D.new()
	get_parent().add_child(n)
	n.global_position = from
	var core := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.07
	cm.height = 0.55
	cm.radial_segments = 10
	core.mesh = cm
	core.material_override = _neon_mat(BOLT)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core.basis = Basis(Quaternion(Vector3.UP, dir)) if dir.y > -0.999 else Basis.IDENTITY
	n.add_child(core)
	var l := OmniLight3D.new()
	l.light_color = Color(0.3, 0.9, 1.0)
	l.light_energy = 1.2
	l.omni_range = 3.0
	n.add_child(l)
	_bolts.append({"node": n, "vel": dir * shot_speed, "age": 0.0})

func _update_bolts(delta: float) -> void:
	for i in range(_bolts.size() - 1, -1, -1):
		var b: Dictionary = _bolts[i]
		var n := b["node"] as Node3D
		b["age"] = float(b["age"]) + delta
		n.global_position += (b["vel"] as Vector3) * delta
		var gone := float(b["age"]) > 2.6 or (ground.is_valid() and n.global_position.y < float(ground.call(n.global_position.x, n.global_position.z)) + 0.02)
		if _targetable() and n.global_position.distance_to(_player_pos() + Vector3(0, 0.95, 0)) < 0.72:
			var keep := contact_damage
			contact_damage = shot_damage
			hit_player.emit(self)
			contact_damage = keep
			gone = true
		if gone:
			n.queue_free()
			_bolts.remove_at(i)
