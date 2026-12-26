extends Node3D
## Projectile for the relics_poc proof of concept. One script, four kinds:
##   PELLET  Pocket Buckshot shell fragment: fast, straight, knocks the target back.
##   KNIFE   Throwing Knife: fast, light, stops at the first thing it hits.
##   AXE     Throwing Axe: tumbles end over end, ricochets off walls / floor and from foe to foe (`bounces_left` times).
##   ORB     Volleyball kinetic orb: arcs under gravity, bounces off the floor and off enemies, and hits harder the longer it
##           has been airborne (`damage` + `airtime` x `damage_per_second`, capped at `max_damage`).
## The manager (relics_poc.gd) fills in the values and is asked for enemies / damage through duck-typed calls
## (get_enemies, deal_damage, push_enemy, nearest_enemy), so this script has no dependency on the live game code.
## Walls and floors are found with a physics ray; enemies are hit by distance to their get_hit_center(), the same way the
## Laser Light Blade finds them.

const RelicFx := preload("res://scripts/relics_poc/relic_fx.gd")

enum Kind { PELLET, KNIFE, AXE, ORB }

var kind: int = Kind.KNIFE
var relic_id: String = ""
var manager: Node
var player: Node3D
var velocity: Vector3 = Vector3.ZERO
var damage: float = 1.0
var element: String = ""
var gravity: float = 0.0
var lifetime: float = 3.0
var bounces_left: int = 0
var hit_radius: float = 0.6
var spin: float = 0.0
var knockback: float = 0.0
var restitution: float = 0.8
var retarget_range: float = 12.0
var color: Color = Color(0.4, 0.9, 1.0)
# ORB only
var body_radius: float = 0.26
var damage_per_second: float = 1.0
var max_damage: float = 10.0
var hop_time: float = 1.0
var floor_keep: float = 0.5
var airtime: float = 0.0
# PELLET only: passes through enemies (each is struck once) / uses this model instead of the buckshot pellet
var pierce: bool = false
var custom_model: Node3D

var _model: Node3D
var _spin_node: Node3D
var _age: float = 0.0
var _recent: Dictionary = {} # enemy instance id -> msec before which it cannot be struck again
var _orb_mat: ShaderMaterial
var _light: OmniLight3D
var _trail: CPUParticles3D
var _done: bool = false

func _ready() -> void:
	match kind:
		Kind.PELLET:
			_model = custom_model if custom_model != null else RelicFx.pellet_model()
			if custom_model != null and spin != 0.0:
				_spin_node = _model
			add_child(_model)
		Kind.KNIFE:
			_model = RelicFx.knife_model()
			add_child(_model)
			_spin_node = _model
		Kind.AXE:
			var pivot := Node3D.new() # turns the axe's flat plane into the flight direction
			pivot.rotation.y = PI * 0.5
			add_child(pivot)
			_model = RelicFx.axe_model()
			pivot.add_child(_model)
			_spin_node = _model
		Kind.ORB:
			var orb := RelicFx.orb_model(body_radius)
			_orb_mat = orb.material_override as ShaderMaterial
			_model = orb
			add_child(_model)
	if kind != Kind.PELLET:
		_light = OmniLight3D.new()
		_light.light_color = color
		_light.light_energy = 1.2
		_light.omni_range = 3.0
		add_child(_light)
		_trail = CPUParticles3D.new()
		_trail.local_coords = false
		_trail.amount = 14
		_trail.lifetime = 0.3
		_trail.spread = 180.0
		_trail.initial_velocity_min = 0.1
		_trail.initial_velocity_max = 0.5
		_trail.gravity = Vector3.ZERO
		var g := Gradient.new()
		g.set_color(0, Color(color.r, color.g, color.b, 0.9))
		g.set_color(1, Color(color.r, color.g, color.b, 0.0))
		_trail.color_ramp = g
		_trail.mesh = RelicFx.particle_quad(0.07, true)
		add_child(_trail)
	_orient()

func _physics_process(delta: float) -> void:
	if _done:
		return
	_age += delta
	if _age >= lifetime or manager == null or not is_instance_valid(manager):
		_finish(false)
		return
	velocity.y -= gravity * delta
	var from := global_position
	var to := from + velocity * delta
	var hit := _ray(from, to)
	if hit.is_empty():
		global_position = to
	else:
		_on_world_hit(hit)
		if _done:
			return
	if kind == Kind.ORB:
		airtime += delta
		var charge := clampf(_orb_damage() / maxf(max_damage, 0.01), 0.0, 1.0)
		if _orb_mat != null:
			_orb_mat.set_shader_parameter("charge", charge)
		if _light != null:
			_light.light_energy = 1.0 + charge * 3.0
		_model.rotate_object_local(Vector3.RIGHT, delta * 7.0)
	elif _spin_node != null:
		_spin_node.rotate_object_local(Vector3(0.0, 0.0, 1.0), spin * delta)
	_orient()
	_check_enemies(from, global_position)

func _orient() -> void:
	if kind != Kind.ORB and is_inside_tree():
		RelicFx.face_dir(self, velocity)

func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var world := get_world_3d()
	if world == null or from.is_equal_approx(to):
		return {}
	var margin := body_radius if kind == Kind.ORB else 0.05
	var q := PhysicsRayQueryParameters3D.create(from, to + (to - from).normalized() * margin)
	if player != null and is_instance_valid(player) and player is CollisionObject3D:
		q.exclude = [(player as CollisionObject3D).get_rid()]
	return world.direct_space_state.intersect_ray(q)

func _orb_damage() -> float:
	return minf(damage + airtime * damage_per_second, max_damage)

func _on_world_hit(hit: Dictionary) -> void:
	var n: Vector3 = hit["normal"]
	var p: Vector3 = hit["position"]
	match kind:
		Kind.PELLET, Kind.KNIFE:
			global_position = p
			RelicFx.burst(_host(), p, color, 8, 3.0, -6.0, 0.3, 0.06, n, 70.0)
			_finish(false)
		Kind.AXE:
			global_position = p + n * 0.12
			RelicFx.burst(_host(), p, color, 12, 4.0, -6.0, 0.35, 0.07, n, 70.0)
			if bounces_left <= 0:
				_finish(true)
				return
			bounces_left -= 1
			var speed := velocity.length()
			velocity = velocity.bounce(n)
			velocity.y *= 0.35 # stay at fighting height instead of sailing into the ceiling
			var next: Node3D = manager.call("nearest_enemy", global_position, retarget_range, [], true)
			if next != null:
				var to: Vector3 = (next.call("get_hit_center") as Vector3) - global_position
				if to.normalized().dot(n) > 0.1:
					velocity = to
			velocity = velocity.normalized() * speed
		Kind.ORB:
			global_position = p + n * body_radius
			velocity = velocity.bounce(n) * restitution
			RelicFx.burst(_host(), p, color, 8, 2.5, -5.0, 0.3, 0.06, n, 80.0)
			if n.y > 0.6: # floor touch: the rally loses part of its charge, then it is bumped back up at a target
				airtime *= clampf(floor_keep, 0.0, 1.0)
				var next: Node3D = manager.call("nearest_enemy", global_position, retarget_range, [], false)
				if next != null:
					velocity = _lob_to(next.call("get_hit_center") as Vector3)
				else:
					velocity.y = maxf(velocity.y, 5.0)

## Launch velocity that lands on `target` after hop_time seconds under this projectile's gravity.
func _lob_to(target: Vector3) -> Vector3:
	var t := maxf(hop_time, 0.2)
	var v := (target - global_position) / t
	v.y += 0.5 * gravity * t
	return v

func _check_enemies(a: Vector3, b: Vector3) -> void:
	var now := Time.get_ticks_msec()
	var list: Array = manager.call("get_enemies")
	for e in list:
		var en := e as Node3D
		if en == null or not is_instance_valid(en):
			continue
		var id := en.get_instance_id()
		if int(_recent.get(id, 0)) > now:
			continue
		var c: Vector3 = en.call("get_hit_center")
		var closest := Geometry3D.get_closest_point_to_segment(c, a, b)
		if closest.distance_to(c) > hit_radius + (body_radius if kind == Kind.ORB else 0.0):
			continue
		_strike(en, c, id, now)
		if _done:
			return

func _strike(en: Node3D, c: Vector3, id: int, now: int) -> void:
	match kind:
		Kind.PELLET:
			manager.call("deal_damage", en, damage, element, relic_id)
			if knockback > 0.0:
				manager.call("push_enemy", en, Vector3(velocity.x, 0.0, velocity.z).normalized() * knockback)
			if pierce:
				_recent[id] = now + 4000
				RelicFx.burst(_host(), c, color, 10, 3.5, -5.0, 0.3, 0.07)
			else:
				_finish(false)
		Kind.KNIFE:
			manager.call("deal_damage", en, damage, element, relic_id)
			RelicFx.burst(_host(), c, color, 10, 3.5, -6.0, 0.3, 0.07)
			_finish(false)
		Kind.AXE:
			manager.call("deal_damage", en, damage, element, relic_id)
			RelicFx.burst(_host(), c, color, 14, 4.5, -6.0, 0.35, 0.08)
			_recent[id] = now + 700
			if bounces_left <= 0:
				_finish(true)
				return
			bounces_left -= 1
			var speed := velocity.length()
			var next: Node3D = manager.call("nearest_enemy", c, retarget_range, [en], true)
			if next != null:
				velocity = ((next.call("get_hit_center") as Vector3) - global_position).normalized() * speed
			else:
				var away := global_position - c
				away.y = 0.0
				if away.length_squared() < 0.0001:
					away = -velocity
				velocity = velocity.bounce(away.normalized()).normalized() * speed
				velocity.y = 0.0
		Kind.ORB:
			var dmg := _orb_damage()
			manager.call("deal_damage", en, dmg, element, relic_id)
			RelicFx.float_text(_host(), c + Vector3(0.0, 1.1, 0.0), "ORB %.1f // %.1fs AIR" % [dmg, airtime], color, 24)
			RelicFx.burst(_host(), c, color, 16, 4.5, -5.0, 0.4, 0.09)
			RelicFx.shock_ring(_host(), Vector3(c.x, en.global_position.y + 0.06, c.z), 0.9 + dmg * 0.12, color, 0.35, 16.0)
			airtime = 0.0
			_recent[id] = now + 450
			var next: Node3D = manager.call("nearest_enemy", c, retarget_range, [en], false)
			if next == null:
				next = en # alone: keep the rally going on the same target
			global_position = c + Vector3(0.0, 0.5, 0.0)
			velocity = _lob_to(next.call("get_hit_center") as Vector3)

func _host() -> Node:
	return get_parent()

func _finish(sparks: bool) -> void:
	if _done:
		return
	_done = true
	if sparks:
		RelicFx.burst(_host(), global_position, color, 14, 3.5, -6.0, 0.4, 0.08)
	queue_free()
