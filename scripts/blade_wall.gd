extends RefCounted
## Laser Light Blade vs. walls, shared by every car that resolves slash hits (car_base.gd and the cars with their own copy).
##   BladeWall.blocked(car, player, origin, target)    true when a wall stands between the swing and that target: no damage.
##   BladeWall.try_bounce(car, player, origin, facing, reach)
##                                                     when the swing hit nothing and a wall is right in front, the blade
##                                                     bounces off it: sparks at the impact, a metal clank, the swing snaps back
##                                                     and Space Nomad is nudged away from the wall. Returns true on a bounce.
## Physics rays only: enemies are scripted Node3Ds (their EnemyBody is an Area3D, which rays skip), so a ray that reaches a solid
## collider before the target means a wall, floor or prop is in the way. Colliders that belong to a blade target (a boss's own
## body) never count as walls, and neither does a separate solid body that an enemy stands inside (the Hivemind Host's trunk is a
## StaticBody3D next to the enemy node): such a body is part of the enemy, so hits register and the blade does not bounce. Walls with collision switched off (the Backrooms no-collision partitions) let the blade through,
## the same as they let you walk through.

## Fastest Space Nomad is pushed back from the wall on a bounce (m/s, eased out by normal movement).
static var bounce_push_speed: float = 3.5
## Extra wait (seconds) before the next swing after a bounce.
static var bounce_lockout: float = 0.22
## A wall closer than this share of the blade reach makes the swing bounce.
static var bounce_reach_share: float = 0.8
## Linear volume of the clank (1.0 = full).
static var clank_volume: float = 0.75
## Faces steeper than this (normal.y below it) count as walls for the bounce; floors and gentle ramps never bounce the blade.
const WALL_NORMAL_MAX_Y := 0.6
const SFX_BUS := &"SFX"

static var _clank: AudioStreamWAV

## True when solid geometry blocks the line from the swing origin to the target's hit centre. Two rays (chest and a little
## higher) must both be blocked, so an enemy half behind a low crate or a door frame can still be hit.
static func blocked(car: Node3D, player: Node3D, origin: Vector3, target: Node3D) -> bool:
	if car == null or target == null or not car.is_inside_tree() or not target.has_method("get_hit_center"):
		return false
	var space := car.get_world_3d().direct_space_state
	var aim: Vector3 = target.call("get_hit_center")
	var own := _bodies_around(space, target)
	for dy in [0.0, 0.45]:
		var a := origin + Vector3(0.0, dy, 0.0)
		var b := aim + Vector3(0.0, dy * 0.5, 0.0)
		if _first_solid(space, player, a, b, 0.3, own).is_empty():
			return false
	return true

## When a wall is within reach straight ahead, bounce the blade off it. Call only when the swing hit no enemy.
static func try_bounce(car: Node3D, player: Node3D, origin: Vector3, facing: Vector3, reach: float) -> bool:
	if car == null or player == null or not car.is_inside_tree() or facing.length_squared() < 0.0001:
		return false
	var space := car.get_world_3d().direct_space_state
	var hit := _first_solid(space, player, origin, origin + facing.normalized() * maxf(reach * bounce_reach_share, 0.5), 0.0)
	if hit.is_empty():
		return false
	var n: Vector3 = hit["normal"]
	if absf(n.y) > WALL_NORMAL_MAX_Y:
		return false
	# The solid thing ahead is an enemy's own body (a rooted enemy's trunk): never a wall, so no bounce.
	for t in car.get_tree().get_nodes_in_group("blade_target"):
		var t3 := t as Node3D
		if t3 == null or not t3.is_inside_tree() or t3.global_position.distance_to(origin) > reach + 8.0:
			continue
		if _bodies_around(space, t3).has(hit["rid"]):
			return false
	_bounce(car, player, hit["position"], n)
	return true

# ---------------------------------------------------------------- internals

## First solid hit from a to b that is not the player or part of a blade target, ignoring hits within `end_slack` of b.
static func _first_solid(space: PhysicsDirectSpaceState3D, player: Node3D, a: Vector3, b: Vector3, end_slack: float, skip: Array[RID] = []) -> Dictionary:
	var exclude: Array[RID] = skip.duplicate()
	if player is CollisionObject3D:
		exclude.append((player as CollisionObject3D).get_rid())
	var total := a.distance_to(b)
	for i in 6:
		var q := PhysicsRayQueryParameters3D.create(a, b)
		q.exclude = exclude
		q.collide_with_areas = false
		q.hit_back_faces = false
		var res := space.intersect_ray(q)
		if res.is_empty():
			return {}
		if _is_enemy_part(res.get("collider")):
			exclude.append(res["rid"])
			continue
		# A zero normal means the ray started inside a shape (the swing origin is in a prop): no reliable answer, so no block.
		if (res["normal"] as Vector3).length_squared() < 0.0001:
			return {}
		if a.distance_to(res["position"]) > total - end_slack:
			return {}
		return res
	return {}

## Solid bodies the target stands inside (its hit centre or its middle is within them): they belong to that enemy.
static func _bodies_around(space: PhysicsDirectSpaceState3D, target: Node3D) -> Array[RID]:
	var out: Array[RID] = []
	var pts: Array[Vector3] = [target.global_position + Vector3(0.0, 0.6, 0.0)]
	if target.has_method("get_hit_center"):
		pts.append(target.call("get_hit_center"))
	for p in pts:
		var q := PhysicsPointQueryParameters3D.new()
		q.position = p
		q.collide_with_areas = false
		for r in space.intersect_point(q, 8):
			if not out.has(r["rid"]):
				out.append(r["rid"])
	return out

static func _is_enemy_part(obj) -> bool:
	var n := obj as Node
	var depth := 0
	while n != null and depth < 8:
		if n.is_in_group("blade_target"):
			return true
		n = n.get_parent()
		depth += 1
	return false

static func _bounce(car: Node3D, player: Node3D, at: Vector3, normal: Vector3) -> void:
	_sparks(car, at, normal)
	_play_clank(car)
	var away := Vector3(normal.x, 0.0, normal.z)
	if away.length_squared() > 0.0001 and player is CharacterBody3D:
		var body := player as CharacterBody3D
		body.velocity += away.normalized() * bounce_push_speed
	_recoil_swing(player)

## The swing snaps back: the blade's sweep is reversed and the slash clip plays backwards from where it was.
static func _recoil_swing(player: Node3D) -> void:
	var blade := player.get("equipped_weapon_visual") as Node3D
	if blade != null and blade.is_inside_tree():
		var old_tw = player.get("_slash_tween")
		if old_tw is Tween and (old_tw as Tween).is_valid():
			(old_tw as Tween).kill()
		var tw := blade.create_tween()
		tw.tween_property(blade, "rotation:y", -blade.rotation.y * 0.8, 0.05)
		tw.tween_property(blade, "rotation:y", blade.rotation.y * 0.25, 0.06)
		tw.tween_property(blade, "rotation:y", 0.0, 0.1)
	var ap := player.get("anim_player") as AnimationPlayer
	if ap != null and ap.is_playing() and ap.current_animation != &"":
		var clip := StringName(ap.current_animation)
		var at := ap.current_animation_position
		ap.play_backwards(clip, 0.0)
		ap.seek(at, true)
		if player.get("action_clip_until_msec") != null:
			player.set("action_clip_until_msec", Time.get_ticks_msec() + int(minf(at, 0.3) * 1000.0))

static func _sparks(car: Node3D, at: Vector3, normal: Vector3) -> void:
	var root := Node3D.new()
	root.name = "BladeWallSparks"
	car.add_child(root)
	root.global_position = at + normal * 0.04
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 22
	p.lifetime = 0.38
	p.local_coords = false
	p.direction = normal
	p.spread = 60.0
	p.initial_velocity_min = 2.5
	p.initial_velocity_max = 6.5
	p.gravity = Vector3(0.0, -11.0, 0.0)
	p.damping_min = 1.0
	p.damping_max = 3.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	var qm := QuadMesh.new()
	qm.size = Vector2(0.05, 0.05)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.vertex_color_use_as_albedo = true
	qm.material = mat
	p.mesh = qm
	var ramp := Gradient.new()
	ramp.set_color(0, Color(3.0, 2.8, 2.2, 1.0))
	ramp.set_color(1, Color(2.2, 0.8, 0.15, 0.0))
	ramp.add_point(0.35, Color(2.6, 1.6, 0.5, 1.0))
	p.color_ramp = ramp
	root.add_child(p)
	p.emitting = true
	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.8, 0.5)
	flash.light_energy = 2.5
	flash.omni_range = 2.5
	root.add_child(flash)
	var tw := root.create_tween()
	tw.tween_property(flash, "light_energy", 0.0, 0.14)
	tw.tween_interval(0.5)
	tw.tween_callback(root.queue_free)

static func _play_clank(owner_node: Node) -> void:
	if clank_volume <= 0.0001 or owner_node == null or not owner_node.is_inside_tree():
		return
	if _clank == null:
		_clank = _make_clank()
	var a := AudioStreamPlayer.new()
	a.stream = _clank
	a.bus = SFX_BUS if AudioServer.get_bus_index(SFX_BUS) != -1 else &"Master"
	a.volume_db = linear_to_db(clank_volume)
	a.pitch_scale = randf_range(0.93, 1.07)
	owner_node.get_tree().root.add_child(a)
	a.finished.connect(a.queue_free)
	a.play()

## A short metallic clank built in code: a noise tick plus inharmonic ringing partials that die away fast.
static func _make_clank() -> AudioStreamWAV:
	var rate := 22050
	var count := int(rate * 0.34)
	var partials := [[1870.0, 1.0, 16.0], [2710.0, 0.62, 20.0], [3990.0, 0.42, 26.0], [5480.0, 0.26, 34.0], [960.0, 0.38, 11.0]]
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var buf := PackedFloat32Array()
	buf.resize(count)
	var peak := 0.0001
	for i in count:
		var t := float(i) / rate
		var v := 0.0
		for pt in partials:
			v += sin(TAU * pt[0] * t) * pt[1] * exp(-t * pt[2])
		if t < 0.008:
			v += rng.randf_range(-1.0, 1.0) * 1.4 * (1.0 - t / 0.008)
		v *= minf(t / 0.0015, 1.0)
		buf[i] = v
		peak = maxf(peak, absf(v))
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		data.encode_s16(i * 2, int(clampf(buf[i] / peak * 0.85, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w
