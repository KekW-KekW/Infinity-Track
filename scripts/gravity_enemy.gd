extends "res://scripts/zone_enemy_base.gd"
## Gravity Car enemies (gravity_car_1). All hover in zero G and crash to the deck, stunned, when a gravity surge hits; they stay
## grounded (still turning and shooting, but unable to move) until zero G returns. `kind` picks the unit:
##   "eye"     Cyber Eye: armoured hovering eyeball. Telegraphs each shot (pupil tightens, an aim line locks on) and then fires
##             a star (gravity_star.gd) at the locked spot.
##   "slammer" Graviton Pulsar: spiked ram. Drifts over Space Nomad, paints a warning ring on the deck, then slams down; the
##             shock ring only hurts anyone standing in it, so a (floaty) jump clears it. It stays embedded for a moment.
##   "warden"  the big Cyber Eye (`is_big`): tougher, fires a fan of `star_count` stars and drags Space Nomad in with a
##             telegraphed gravity pull.
## Element tag from the car (`gravity_enemy_element`, default Earth). Optional model for the eyes:
## res://assets/enemies/cyber_eye.glb (replaces the code-built eye). Tunables are pushed in by gravity_car_1.gd.

const GravityStar := preload("res://scripts/gravity_star.gd")
## Reused only for the hivemind car's yellow stun-star mesh.
const StarSource := preload("res://scripts/hivemind_enemy.gd")
const Kit := preload("res://scripts/gravity_deck_builder.gd")
const Mats := preload("res://scripts/gravity_materials.gd")

const FALL_ACCEL := 9.8
const RISE_SPEED := 3.0
enum { SLAM_HOVER, SLAM_WINDUP, SLAM_DROP, SLAM_GROUNDED, SLAM_RISE }
enum { PULL_IDLE, PULL_WINDUP, PULL_ACTIVE }

var kind: String = "eye"
var star_fire_interval: float = 2.0
var star_flight_time: float = 1.0
var star_damage: float = 6.0
var star_range: float = 15.0
var star_size: float = 0.12
## Stars per volley (the fan is spread sideways by `star_spread` metres at the player's position).
var star_count: int = 1
var star_spread: float = 2.5
## Seconds the aim line shows before a shot leaves (the telegraph). It tracks for the first 60%, then locks.
var charge_time: float = 0.6
## Large Cyber Eye variant.
var is_big: bool = false
var eye_scale: float = 1.0
var iris_color: Color = Color(0.2, 1.6, 2.4)
## Set every frame by gravity_car_1.gd: true during a gravity surge, so the unit drops to the deck.
var gravity_normal: bool = false
static var _perf_ring_mesh: TorusMesh
## Seconds a unit is stunned (yellow stars, no attacks, no contact damage) after it hits the deck. 0 = no stun.
var fall_stun_seconds: float = 1.0
var stun_left: float = 0.0
## ---- Graviton Pulsar slam.
var slam_range: float = 5.5
var slam_windup: float = 1.1
var slam_radius: float = 3.4
var slam_damage: float = 14.0
var slam_recover: float = 2.4
var slam_cooldown: float = 2.2
## ---- Warden gravity pull.
var pull_interval: float = 7.0
var pull_windup: float = 1.2
var pull_duration: float = 2.2
var pull_speed: float = 3.0
var pull_range: float = 9.0
## Car that shows attack captions (only when CheatState.show_attack_hints() allows it).
var hint_sink: Node = null

var _stars: Node3D
var _height: float = -1.0
var _hover_y: float = 0.0
var _ground: float = 0.0
var _fall_speed: float = 0.0
var _fire_t: float = 0.0
var _aiming: bool = false
var _aim_targets: Array[Vector3] = []
var _aim_lines: Array[MeshInstance3D] = []
var _aim_mat: ShaderMaterial
var _eye_mat: ShaderMaterial
var _glow_mat: StandardMaterial3D
var _glow_base: float = 2.4
var _lid_up: Node3D
var _lid_down: Node3D
var _lid: float = 0.0
var _blink_t: float = 3.0
var _crown: Node3D
var _ring: MeshInstance3D
var _ring_mat: ShaderMaterial
var _slam_state: int = SLAM_HOVER
var _slam_t: float = 0.0
var _slam_cd: float = 1.5
var _slam_point: Vector3 = Vector3.ZERO
var _pull_state: int = PULL_IDLE
var _pull_t: float = 0.0
var _pull_cd: float = 4.0
var _base_contact: float = 9.0
var _elem_mult: float = 1.0

func _configure() -> void:
	if is_big:
		kind = "warden"
	if kind == "warden":
		is_big = true
	model_path = "" if kind == "slammer" else "res://assets/enemies/cyber_eye.glb"
	model_height = 1.0 * eye_scale
	contact_damage = 14.0 if is_big else (11.0 if kind == "slammer" else 9.0)
	_base_contact = contact_damage
	spark_color = iris_color
	if hover_height <= 0.0:
		hover_height = 2.5
	hover_bob = 0.25 if kind == "slammer" else 0.5
	lunge_period = 0.0
	touch_radius = 1.1 * eye_scale
	_hit_offset = Vector3(0.0, (0.75 if kind == "slammer" else 0.5) * eye_scale, 0.0)
	_fire_t = randf_range(0.8, maxf(star_fire_interval, 1.0)) + charge_time
	_slam_cd = randf_range(1.0, 2.5)
	_pull_cd = randf_range(3.0, 5.0)
	_blink_t = randf_range(1.0, 5.0)

func _on_ready_done() -> void:
	_rig.scale = Vector3.ONE * eye_scale
	_elem_mult = contact_damage / maxf(_base_contact, 0.001)
	_build_telegraphs()

# ---------------------------------------------------------------- models

func _build_placeholder() -> void:
	if kind == "slammer":
		_build_pulsar()
	else:
		_build_eye()

func _glow(energy: float) -> StandardMaterial3D:
	var base := Color(clampf(iris_color.r, 0.0, 1.0), clampf(iris_color.g, 0.0, 1.0), clampf(iris_color.b, 0.0, 1.0)) * 0.3
	return _mat(base, 0.3, 0.0, iris_color, energy)

static func _radial(a: float) -> Vector3:
	return Vector3(cos(a), sin(a), 0.0)

func _add_eyeball(parent: Node3D, center: Vector3, radius: float) -> void:
	var eye := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 32
	sm.rings = 16
	eye.mesh = sm
	_eye_mat = Mats.eyeball(iris_color)
	eye.material_override = _eye_mat
	eye.position = center
	eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(eye)
	# Cornea: a clear glossy dome over the iris.
	var cornea := MeshInstance3D.new()
	var cm := SphereMesh.new()
	cm.radius = radius * 1.03
	cm.height = radius * 2.06
	cornea.mesh = cm
	var gm := StandardMaterial3D.new()
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.albedo_color = Color(0.8, 0.92, 1.0, 0.08)
	gm.roughness = 0.02
	gm.metallic_specular = 1.0
	cornea.material_override = gm
	cornea.position = center + Vector3(0.0, 0.0, radius * 0.03)
	cornea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(cornea)

func _build_eye() -> void:
	var shell := _mat(Color(0.17, 0.19, 0.27), 0.34, 0.85)
	var plate := _mat(Color(0.44, 0.47, 0.58), 0.26, 0.9)
	var dark := _mat(Color(0.045, 0.05, 0.075), 0.5, 0.6)
	var trim := _mat(Color(0.75, 0.48, 0.2), 0.3, 0.95) if is_big else plate
	_glow_mat = _glow(_glow_base)
	var c := Vector3(0.0, 0.5, 0.0)
	var face := Basis(Vector3(1.0, 0.0, 0.0), PI * 0.5)
	var kit := Kit.new()
	# Rear armour shell, socket bezel and brow ring.
	kit.ball(shell, c + Vector3(0.0, 0.0, -0.1), 0.45, 18, 10, Vector3(1.0, 1.0, 0.92))
	kit.ring(plate, Transform3D(face, c + Vector3(0.0, 0.0, 0.13)), 0.385, 0.05, 24, 8)
	kit.ring(trim, Transform3D(face, c + Vector3(0.0, 0.0, 0.02)), 0.455, 0.035, 24, 6)
	kit.ring(_glow_mat, Transform3D(face, c + Vector3(0.0, 0.0, -0.3)), 0.43, 0.018, 24, 6)
	# Six swept armour petals.
	for k in 6:
		var a := TAU * (float(k) + 0.5) / 6.0
		var rad := _radial(a)
		kit.beam(plate, c + rad * 0.43 + Vector3(0.0, 0.0, 0.1), c + rad * 0.57 + Vector3(0.0, 0.0, -0.4), 0.24, 0.05, 0.018, rad)
		kit.beam(dark, c + rad * 0.5 + Vector3(0.0, 0.0, -0.08), c + rad * 0.59 + Vector3(0.0, 0.0, -0.3), 0.07, 0.03, 0.0, rad)
		kit.bolt(trim, c + rad * 0.475 + Vector3(0.0, 0.0, 0.03), 0.022, rad)
	# Thruster bell with a hot nozzle.
	kit.tube(dark, c + Vector3(0.0, 0.0, -0.46), c + Vector3(0.0, 0.0, -0.76), 0.22, 0.13, 12)
	kit.ring(plate, Transform3D(face, c + Vector3(0.0, 0.0, -0.6)), 0.19, 0.025, 16, 6)
	kit.ball(_glow_mat, c + Vector3(0.0, 0.0, -0.74), 0.11, 10, 6, Vector3(1.0, 1.0, 0.5))
	# Stabiliser fins with tip lights.
	var fins := 6 if is_big else 3
	for k in fins:
		var a2 := PI * 0.5 + TAU * float(k) / float(fins)
		var rad2 := _radial(a2)
		var tip := c + rad2 * 0.86 + Vector3(0.0, 0.0, -0.58)
		kit.beam(shell, c + rad2 * 0.4 + Vector3(0.0, 0.0, -0.2), tip, 0.035, 0.22, 0.012, rad2)
		kit.beam(plate, c + rad2 * 0.5 + Vector3(0.0, 0.0, -0.36), tip + Vector3(0.0, 0.0, 0.03), 0.045, 0.06, 0.012, rad2)
		kit.ball(_glow_mat, tip, 0.04, 6, 4)
	# Sensor pods and the hover emitter underneath.
	for sx in [-1.0, 1.0]:
		var s: float = sx
		kit.tube(plate, c + Vector3(s * 0.4, 0.0, -0.05), c + Vector3(s * 0.53, 0.06, -0.05), 0.03, -1.0, 6)
		kit.ball(dark, c + Vector3(s * 0.54, 0.06, -0.05), 0.08, 8, 6, Vector3(0.8, 0.8, 1.3))
		kit.ball(_glow_mat, c + Vector3(s * 0.54, 0.06, 0.05), 0.03, 6, 4)
	kit.tube(dark, c + Vector3(0.0, -0.4, -0.08), c + Vector3(0.0, -0.57, -0.08), 0.1, 0.17, 10)
	kit.ring(_glow_mat, Transform3D(Basis.IDENTITY, c + Vector3(0.0, -0.58, -0.08)), 0.15, 0.025, 14, 6)
	kit.commit(_rig, "EyeShell", false)
	_add_eyeball(_rig, c, 0.4)
	# Armoured eyelids (two shells that close when the eye is stunned or blinks).
	for up in [true, false]:
		var pivot := Node3D.new()
		pivot.position = c
		_rig.add_child(pivot)
		var lid := MeshInstance3D.new()
		var hm := SphereMesh.new()
		hm.radius = 0.428
		hm.height = 0.428
		hm.is_hemisphere = true
		hm.radial_segments = 24
		hm.rings = 8
		lid.mesh = hm
		lid.material_override = shell
		lid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(lid)
		if up:
			_lid_up = pivot
		else:
			_lid_down = pivot
	_set_lids(0.0)
	if is_big:
		# Warden crown: a slow halo of blade shards around the eye.
		_crown = Node3D.new()
		_crown.position = c
		_rig.add_child(_crown)
		var ck := Kit.new()
		ck.ring(_glow_mat, Transform3D(face, Vector3(0.0, 0.0, -0.12)), 0.74, 0.016, 32, 6)
		for k in 8:
			var a3 := TAU * float(k) / 8.0
			var rad3 := _radial(a3)
			ck.prism(plate, Kit.rect(0.16, 0.05, 0.015), Kit.frame(rad3 * 0.68 + Vector3(0.0, 0.0, -0.12), rad3 * 1.02 + Vector3(0.0, 0.0, -0.2), Vector3(0.0, 0.0, 1.0)), 0.0, 0.35, true, Kit.rect(0.03, 0.02, 0.005))
			ck.ball(_glow_mat, rad3 * 0.66 + Vector3(0.0, 0.0, -0.12), 0.03, 6, 4)
		ck.commit(_crown, "Crown", false)

func _build_pulsar() -> void:
	var shell := _mat(Color(0.11, 0.12, 0.17), 0.4, 0.85)
	var plate := _mat(Color(0.4, 0.42, 0.5), 0.28, 0.9)
	var brass := _mat(Color(0.72, 0.46, 0.2), 0.32, 0.95)
	_glow_mat = _glow(_glow_base)
	var c := Vector3(0.0, 0.75, 0.0)
	var face := Basis(Vector3(1.0, 0.0, 0.0), PI * 0.5)
	var kit := Kit.new()
	kit.ball(shell, c, 0.48, 16, 10)
	kit.ring(plate, Transform3D(Basis.IDENTITY, c), 0.5, 0.075, 22, 8)
	kit.ring(_glow_mat, Transform3D(Basis.IDENTITY, c + Vector3(0.0, 0.15, 0.0)), 0.455, 0.022, 22, 6)
	kit.ring(_glow_mat, Transform3D(Basis.IDENTITY, c + Vector3(0.0, -0.15, 0.0)), 0.455, 0.022, 22, 6)
	# Spikes: a crown of six plus one on top, each on a ball joint with a brass collar.
	var dirs: Array[Vector3] = [Vector3.UP]
	for k in 6:
		var a := TAU * float(k) / 6.0 + PI / 6.0
		dirs.append(Vector3(cos(a) * 0.86, 0.5, sin(a) * 0.86).normalized())
	for d in dirs:
		kit.ball(shell, c + d * 0.46, 0.15, 8, 6)
		kit.tube(brass, c + d * 0.52, c + d * 0.6, 0.13, 0.12, 8)
		kit.tube(plate, c + d * 0.6, c + d * 1.0, 0.115, 0.0, 8)
	# Ram: collar, hammer head and the impact plate with its field ring.
	kit.tube(shell, c + Vector3(0.0, -0.36, 0.0), c + Vector3(0.0, -0.6, 0.0), 0.3, 0.42, 12)
	kit.ring(brass, Transform3D(Basis.IDENTITY, c + Vector3(0.0, -0.4, 0.0)), 0.32, 0.04, 18, 6)
	kit.yprism(plate, Kit.ngon(0.46, 8), c + Vector3(0.0, -0.72, 0.0), 0.0, 0.12, Kit.ngon(0.42, 8))
	kit.ring(_glow_mat, Transform3D(Basis.IDENTITY, c + Vector3(0.0, -0.7, 0.0)), 0.3, 0.03, 18, 6)
	for k in 4:
		var a2 := TAU * float(k) / 4.0 + PI * 0.25
		kit.bolt(brass, c + Vector3(cos(a2) * 0.36, -0.6, sin(a2) * 0.36), 0.04)
	# Cyclops eye socket in the front.
	kit.ring(plate, Transform3D(face, c + Vector3(0.0, 0.06, 0.44)), 0.17, 0.04, 16, 6)
	kit.commit(_rig, "PulsarShell", false)
	_add_eyeball(_rig, c + Vector3(0.0, 0.06, 0.33), 0.17)

## Aim lines and the floor warning ring live outside the rig (world space) so they do not turn with the body.
func _build_telegraphs() -> void:
	_aim_mat = Mats.energy(iris_color, 1.6, 0.0, 3.0)
	if kind != "slammer":
		for i in maxi(star_count, 1):
			var mi := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 1.0
			cm.bottom_radius = 1.0
			cm.height = 1.0
			cm.radial_segments = 6
			cm.rings = 1
			mi.mesh = cm
			mi.material_override = _aim_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.top_level = true
			mi.visible = false
			add_child(mi)
			_aim_lines.append(mi)
	if kind == "slammer" or is_big:
		_ring = MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(2.0, 2.0)
		_ring.mesh = qm
		_ring_mat = Mats.holo_ring(Color(1.8, 0.45, 0.12) if kind == "slammer" else Color(1.1, 0.35, 1.9))
		_ring.material_override = _ring_mat
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ring.top_level = true
		_ring.visible = false
		add_child(_ring)

func _place_ring(at: Vector3, radius: float, fill: float) -> void:
	if _ring == null:
		return
	_ring.visible = true
	_ring.global_transform = Transform3D(Basis(Vector3(radius, 0.0, 0.0), Vector3(0.0, 0.0, -radius), Vector3(0.0, radius, 0.0)), at + Vector3(0.0, 0.05, 0.0))
	_ring_mat.set_shader_parameter("fill", fill)

func _place_line(mi: MeshInstance3D, a: Vector3, b: Vector3, radius: float) -> void:
	var d := b - a
	var length := d.length()
	if length < 0.05:
		mi.visible = false
		return
	var y := d / length
	var x := y.cross(Vector3.UP)
	if x.length_squared() < 0.0001:
		x = Vector3.RIGHT
	x = x.normalized()
	var z := x.cross(y)
	mi.visible = true
	mi.global_transform = Transform3D(Basis(x * radius, y * length, z * radius), (a + b) * 0.5)

func _hide_aim() -> void:
	_aiming = false
	for mi in _aim_lines:
		mi.visible = false
	if _eye_mat != null:
		_eye_mat.set_shader_parameter("charge", 0.0)

func _hint(text: String) -> void:
	if hint_sink != null and is_instance_valid(hint_sink) and hint_sink.has_method("attack_hint"):
		hint_sink.call("attack_hint", text)

# ---------------------------------------------------------------- update

func _update_enemy(delta: float) -> void:
	var held := position
	super._update_enemy(delta)
	var grounded := gravity_normal or _slam_state == SLAM_WINDUP or _slam_state == SLAM_DROP or _slam_state == SLAM_GROUNDED
	if grounded: # fallen / mid-slam: no chasing or wandering
		position.x = held.x
		position.z = held.z
	_apply_gravity(delta)
	_animate(delta)
	if stun_left > 0.0:
		_update_stunned(delta)
		return
	if kind == "slammer":
		_update_slam(delta)
	else:
		_update_pull(delta)
		_update_shooting(delta)

## Body collision (enemy_body.gd): a fallen or slamming unit stays put, so it blocks but is never shoved along the deck.
func _body_pinned() -> bool:
	return gravity_normal or _slam_state == SLAM_DROP or _slam_state == SLAM_GROUNDED

## Deck height under this unit (hover pads, cargo and the gallery count), so a falling eye lands on what is below it.
func _ground_at(p: Vector3) -> float:
	if not is_inside_tree():
		return 0.0
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, maxf(p.y, 0.3) + 0.05, p.z), Vector3(p.x, -2.0, p.z))
	if player is CollisionObject3D:
		q.exclude = [(player as CollisionObject3D).get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return 0.0
	return maxf((hit["position"] as Vector3).y, 0.0)

## The base class holds the unit at hover height; this overrides it with a fall (surge), a slam, or a float back up (zero G).
func _apply_gravity(delta: float) -> void:
	var hover_y := position.y
	_hover_y = hover_y
	if _height < 0.0:
		_height = hover_y
	if gravity_normal:
		if _slam_state != SLAM_HOVER:
			_slam_state = SLAM_HOVER
			_slam_cd = slam_cooldown
			if _ring != null:
				_ring.visible = false
		var was_up := _height > _ground + 0.001
		if was_up and _fall_speed <= 0.0:
			_ground = _ground_at(Vector3(position.x, _height, position.z))
			was_up = _height > _ground + 0.001
			_hide_aim()
			if was_up:
				position.y = _height
				_spark_burst(false) # sparks as the fall starts
		_fall_speed += FALL_ACCEL * delta
		_height = maxf(_height - _fall_speed * delta, _ground)
		if _height <= _ground:
			_fall_speed = 0.0
			if was_up:
				position.y = _ground
				_spark_burst(true) # and the big burst on impact
				_stun(fall_stun_seconds)
	elif _slam_state == SLAM_HOVER:
		_fall_speed = 0.0
		_ground = 0.0
		_height = move_toward(_height, hover_y, RISE_SPEED * delta)
	else:
		_slam_height(delta, hover_y)
	position.y = _height

func _animate(delta: float) -> void:
	# Blink now and then; lids shut while stunned.
	_blink_t -= delta
	var want := 0.0
	if stun_left > 0.0:
		want = 1.0
	elif _blink_t < 0.14:
		want = 1.0
		if _blink_t <= 0.0:
			_blink_t = randf_range(2.5, 6.0)
	_lid = move_toward(_lid, want, delta * 9.0)
	_set_lids(_lid)
	if _crown != null:
		_crown.rotation.z += delta * (2.6 if _pull_state != PULL_IDLE else 0.7)
	if kind == "slammer":
		var shake := 0.0
		if _slam_state == SLAM_WINDUP:
			shake = 0.1 * clampf(_slam_t / maxf(slam_windup, 0.1), 0.0, 1.0)
		_rig.rotation.z = sin(_time * 38.0) * shake + sin(_time * 1.3) * 0.05
		_rig.rotation.x = cos(_time * 31.0) * shake
	if _glow_mat != null and stun_left <= 0.0:
		var boost := 0.0
		if _slam_state == SLAM_WINDUP or _slam_state == SLAM_DROP:
			boost = 3.5
		elif _aiming or _pull_state != PULL_IDLE:
			boost = 1.8
		_glow_mat.emission_energy_multiplier = move_toward(_glow_mat.emission_energy_multiplier, _glow_base + boost, delta * 12.0)

func _set_lids(k: float) -> void:
	if _lid_up == null:
		return
	var ang := lerpf(-0.95, 0.78, k)
	_lid_up.rotation.x = ang
	_lid_down.rotation.x = PI - ang

func _apply_flash(v: float) -> void:
	super._apply_flash(v)
	if _eye_mat != null:
		_eye_mat.set_shader_parameter("flash", v * 1.2)

# ---------------------------------------------------------------- Cyber Eye: telegraphed star shots

func _muzzle() -> Vector3:
	return global_position + Vector3(0.0, 0.5 * eye_scale, 0.0)

func _fan_targets() -> Array[Vector3]:
	var start := _muzzle()
	var target := _player_pos() + Vector3(0.0, 0.9, 0.0)
	var flat := target - start
	flat.y = 0.0
	var side := Vector3(-flat.z, 0.0, flat.x).normalized() if flat.length_squared() > 0.0001 else Vector3.RIGHT
	var n := maxi(star_count, 1)
	var out: Array[Vector3] = []
	for i in n:
		out.append(target + side * (float(i) - float(n - 1) * 0.5) * star_spread)
	return out

func _update_shooting(delta: float) -> void:
	if not _targetable():
		_hide_aim()
		return
	_face(_flat_to_player(), 10.0, delta)
	if _pull_state != PULL_IDLE:
		_fire_t = maxf(_fire_t, charge_time + 0.4)
		return
	_fire_t -= delta
	var lead := maxf(charge_time, 0.05)
	if not _aiming and _fire_t <= lead:
		if _muzzle().distance_to(_player_pos() + Vector3(0.0, 0.9, 0.0)) > star_range:
			_fire_t = lead + 0.35
			return
		_aiming = true
		_aim_targets = _fan_targets()
		if is_big:
			_hint("ATTACK // STAR FAN // DODGE TIP: SIDESTEP WHEN THE LINES LOCK")
	if not _aiming:
		return
	var k := clampf(1.0 - _fire_t / lead, 0.0, 1.0)
	if k < 0.6:
		_aim_targets = _fan_targets() # still tracking; locks for the last 40%
	if _eye_mat != null:
		_eye_mat.set_shader_parameter("charge", k)
	var start := _muzzle()
	for i in _aim_lines.size():
		if i < _aim_targets.size():
			_place_line(_aim_lines[i], start, _aim_targets[i], (0.012 + 0.03 * k) * (1.6 if is_big else 1.0))
	_aim_mat.set_shader_parameter("power", 0.6 + 2.4 * k)
	if _fire_t <= 0.0:
		var parent := get_parent()
		if parent != null:
			for t in _aim_targets:
				_spawn_star(parent, start, t)
		_hide_aim()
		_fire_t = maxf(star_fire_interval, 0.1) + lead

func _spawn_star(parent: Node, start: Vector3, target: Vector3) -> void:
	var flight := maxf(star_flight_time, 0.05)
	var s := GravityStar.new()
	s.set("velocity", (target - start) / flight)
	s.set("flight_time", flight)
	s.set("contact_damage", star_damage)
	s.set("star_size", star_size)
	s.set("star_color", iris_color)
	s.set("player", player)
	s.set("shooter", self)
	parent.add_child(s)
	s.global_position = start

# ---------------------------------------------------------------- Graviton Pulsar: telegraphed slam

func _update_slam(delta: float) -> void:
	if gravity_normal:
		return
	match _slam_state:
		SLAM_HOVER:
			_slam_cd -= delta
			if _slam_cd <= 0.0 and _targetable() and _flat_to_player().length() <= slam_range and absf(_height - _hover_y) < 0.4:
				_slam_state = SLAM_WINDUP
				_slam_t = 0.0
				_hint("ATTACK // GRAVITON SLAM // DODGE TIP: JUMP AS IT LANDS OR LEAVE THE RING")
		SLAM_WINDUP:
			_slam_t += delta
			var k := clampf(_slam_t / maxf(slam_windup, 0.1), 0.0, 1.0)
			if k < 0.65 and _targetable(): # drift over the target, then lock
				var to := _flat_to_player()
				position += to.limit_length(7.0 * delta)
				_clamp_field()
				_face(to, 8.0, delta)
			_slam_point = Vector3(position.x, _ground_at(Vector3(position.x, minf(_height, _hover_y), position.z)), position.z)
			_place_ring(_slam_point, slam_radius, k)
			if _eye_mat != null:
				_eye_mat.set_shader_parameter("charge", k)
			if k >= 1.0:
				_slam_state = SLAM_DROP
				_fall_speed = 8.0
		SLAM_GROUNDED:
			_slam_t += delta
			if _slam_t >= slam_recover:
				_slam_state = SLAM_RISE
		_:
			pass

## Height during a slam: lift a little in the wind-up, plunge, sit embedded, then float back up.
func _slam_height(delta: float, hover_y: float) -> void:
	match _slam_state:
		SLAM_WINDUP:
			_height = move_toward(_height, hover_y + 1.0, delta * 1.6)
		SLAM_DROP:
			_fall_speed += 70.0 * delta
			_height -= _fall_speed * delta
			if _height <= _slam_point.y:
				_height = _slam_point.y
				_fall_speed = 0.0
				_slam_impact()
		SLAM_RISE:
			_height = move_toward(_height, hover_y, RISE_SPEED * 1.4 * delta)
			if absf(_height - hover_y) < 0.02:
				_slam_state = SLAM_HOVER
				_slam_cd = slam_cooldown
		_:
			pass

func _slam_impact() -> void:
	_slam_state = SLAM_GROUNDED
	_slam_t = 0.0
	position.y = _height
	if _ring != null:
		_ring.visible = false
	if _eye_mat != null:
		_eye_mat.set_shader_parameter("charge", 0.0)
	_spark_burst(true)
	_shock_ring(_slam_point, slam_radius)
	if not _targetable():
		return
	var pp := _player_pos()
	var flat := Vector2(pp.x - _slam_point.x, pp.z - _slam_point.z).length()
	if flat <= slam_radius and pp.y - _slam_point.y < 0.9 and pp.y - _slam_point.y > -1.5:
		var keep := contact_damage
		contact_damage = slam_damage * _elem_mult
		_touch_cd = maxf(_touch_cd, touch_cooldown)
		hit_player.emit(self)
		contact_damage = keep

## Expanding shock ring on the deck.
func _shock_ring(at: Vector3, radius: float) -> void:
	var parent := get_parent() as Node3D
	if parent == null:
		return
	var mi := MeshInstance3D.new()
	if _perf_ring_mesh == null: # one torus shared by every slam
		var tm := TorusMesh.new()
		tm.inner_radius = 0.86
		tm.outer_radius = 1.0
		tm.rings = 40
		tm.ring_segments = 6
		_perf_ring_mesh = tm
	mi.mesh = _perf_ring_mesh
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(2.4, 0.8, 0.25, 1.0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = at + Vector3(0.0, 0.12, 0.0)
	mi.scale = Vector3(0.4, 0.5, 0.4)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(radius, 0.25, radius), 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.42)
	tw.chain().tween_callback(mi.queue_free)

# ---------------------------------------------------------------- Warden: telegraphed gravity pull

func _update_pull(delta: float) -> void:
	if not is_big or _ring == null:
		return
	if gravity_normal or not _targetable():
		if _pull_state != PULL_IDLE:
			_pull_state = PULL_IDLE
			_pull_cd = pull_interval * 0.5
			_ring.visible = false
		return
	var under := Vector3(global_position.x, 0.0, global_position.z)
	match _pull_state:
		PULL_IDLE:
			_pull_cd -= delta
			if _pull_cd <= 0.0 and not _aiming and _flat_to_player().length() <= pull_range:
				_pull_state = PULL_WINDUP
				_pull_t = 0.0
				_hint("ATTACK // GRAVITY PULL // DODGE TIP: RUN OUT OF THE RING")
		PULL_WINDUP:
			_pull_t += delta
			var k := clampf(_pull_t / maxf(pull_windup, 0.1), 0.0, 1.0)
			_place_ring(under, pull_range, k)
			if _eye_mat != null:
				_eye_mat.set_shader_parameter("charge", k)
			if k >= 1.0:
				_pull_state = PULL_ACTIVE
				_pull_t = 0.0
		PULL_ACTIVE:
			_pull_t += delta
			_place_ring(under, pull_range, 1.0 - fmod(_pull_t * 1.6, 1.0))
			var to := -_flat_to_player()
			var dist := to.length()
			var body := player as CharacterBody3D
			if body != null and dist <= pull_range and dist > 1.6:
				body.move_and_collide(to / dist * pull_speed * delta)
			if _pull_t >= pull_duration:
				_pull_state = PULL_IDLE
				_pull_cd = pull_interval
				_ring.visible = false
				if _eye_mat != null:
					_eye_mat.set_shader_parameter("charge", 0.0)

# ---------------------------------------------------------------- stunned

func _stun(seconds: float) -> void:
	if not alive or seconds <= 0.0:
		return
	stun_left = seconds
	_touch_cd = maxf(_touch_cd, seconds)
	_hide_aim()
	if _ring != null:
		_ring.visible = false
	_pull_state = PULL_IDLE
	if _eye_mat != null:
		_eye_mat.set_shader_parameter("dim", 1.0)
	if _glow_mat != null:
		_glow_mat.emission_energy_multiplier = 0.3
	if _stars != null:
		return
	if StarSource._star_mesh == null:
		StarSource._make_star()
	_stars = Node3D.new()
	_stars.name = "StunStars"
	_stars.position.y = (1.6 if kind == "slammer" else 1.25) * eye_scale
	add_child(_stars)
	for i in 4:
		var a := TAU * i / 4.0
		var s := _mesh(_stars, StarSource._star_mesh, StarSource._star_mat, Vector3(cos(a), 0.0, sin(a)) * 0.6 * eye_scale)
		s.rotation.y = a
		s.scale = Vector3.ONE * 0.05

## Same motion as the hivemind stars: the ring spins, each star spins and bobs, and they shrink as the stun ends.
func _update_stunned(delta: float) -> void:
	stun_left = maxf(stun_left - delta, 0.0)
	if _stars != null:
		_stars.rotation.y += delta * 3.4
		var fade := clampf(stun_left / 0.35, 0.05, 1.0)
		for i in _stars.get_child_count():
			var s := _stars.get_child(i) as Node3D
			s.rotation.y += delta * 4.5
			s.position.y = sin(_time * 4.0 + i * 2.1) * 0.07
			s.scale = Vector3.ONE * move_toward(s.scale.x, fade, delta * 7.0)
	if stun_left <= 0.0:
		if _stars != null:
			_stars.queue_free()
			_stars = null
		if _eye_mat != null:
			_eye_mat.set_shader_parameter("dim", 0.0)

func _die() -> void:
	_hide_aim()
	if _ring != null:
		_ring.visible = false
	super._die()
