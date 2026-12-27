extends Node3D
## Flight, deployment and effects for the thrown / ranged / ordnance archetypes of weapon_archetypes_manager.gd.
## One script covers every behaviour, chosen by `kind`:
##   "bolt"       straight or slightly arcing flight (knives, stars, spears, darts, bullets, arrows, pellets); may pierce
##   "boomerang"  curves left / right, bounces enemy to enemy (switching curve), then flies back to the thrower
##   "lob"        ballistic throw that bounces and goes off on a fuse, or bursts on impact (grenades, molotov, launcher shells)
##   "zone"       what a lob leaves behind: fire patch, smoke cloud or a caltrop trap
## Hits are reported to the manager (projectile_hit / explode / zone_tick), which applies damage through Elements and the
## weapon's knockback tier. Walls stop everything: rays are cast along each frame's path, so nothing tunnels through a wall.
## The static fx_* helpers at the bottom draw the swing trails, shock rings, explosions and tether lines for the whole system.

const Models := preload("res://scripts/weapon_archetype_models.gd")

const HIT_RADIUS := 0.55
const LOB_GRAVITY := 14.0
const VISUAL_SCALE := 1.35

var manager: Node
var weapon_id: String = ""
var def: Dictionary = {}
var kind: String = "bolt"
var thrower: Node3D
var direction: Vector3 = Vector3(0.0, 0.0, -1.0)
var blast: Dictionary = {}
## Distance to aim a lob / lofted throw at (<= 0 = the weapon's full range).
var lob_distance: float = -1.0
## Zone settings (kind "zone").
var zone_effect: String = ""
var zone_radius: float = 2.0
var zone_time: float = 4.0

var _vel: Vector3 = Vector3.ZERO
var _travel: float = 0.0
var _range: float = 15.0
var _gravity: float = 0.0
var _hit_ids: Dictionary = {}
var _pierce: int = 0
var _spin: Node3D
var _model: Node3D
var _spin_mode: String = "point"
var _spin_speed: float = 0.0
var _fuse: float = 0.0
var _done: bool = false
var _start: Vector3
var _fwd: Vector3
var _u: float = 0.0
var _duration: float = 1.0
var _second_pass: bool = false
var _blink: OmniLight3D
var _tick: float = 0.0
var _uses: int = 2
var _color: Color = Color(0.2, 0.9, 1.0)
var _rest: bool = false
## Boomerang (Dec 16 rework): -1 = curves left (click), +1 = curves right (hold). Set by the manager before _ready.
var curve_side: float = -1.0
## Per-shot overrides from the manager (bow draw): "range", "speed", "gravity", "no_loft".
var overrides: Dictionary = {}
## Fired from the grenade launcher (goes off on first contact). Hand throws follow each grenade's own rules.
var launched: bool = false
# grenade rules: fuse waits for a surface hit (frag, dynamite, incendiary) / stuck to a surface / pipe bomb beeps
var _fuse_waits: bool = false
var _armed: bool = false
var _stuck: bool = false
var _pipe_elapsed: float = 0.0
var _beep_t: float = 0.0
# smoke cloud: enemies hidden inside it (taken out of "blade_target" so nothing can hit them)
var _hidden: Dictionary = {}
# category 7 throws: straight leg length (7.1), drop-off gravity, ricochets left, falling after a pop-up hit
var _straight_until: float = -1.0
var _drop_g: float = 0.0
var _ricochets: int = 0
var _falling: bool = false
var _leg_origin: Vector3
var _leg_fwd: Vector3
var _returning: bool = false
var _bounces: int = 0
var _bounce_hit: bool = false
var _last_bounced: int = 0
# Dec 26: auto-track (manager.thrown_auto_track): the closest living enemy this throw steers toward
var _home: Node3D
var _home_speed: float = 0.0
var _home_gravity: float = 0.0
var _home_straight: float = -1.0
var _home_limit: float = 0.0
var _arc_mode: bool = false
var _lock_g: float = 0.0
var _lock_init: bool = false
var _lock_sh: float = 1.0
var _lock_t0: float = 1.0

func _ready() -> void:
	if manager != null:
		_color = manager.call("strip_color", weapon_id, 0)
	if kind == "zone":
		_build_zone()
		return
	if not bool(def.get("aim_3d", false)): # aimed guns keep the crosshair's pitch
		direction.y = 0.0
	direction = direction.normalized() if direction.length_squared() > 0.0001 else Vector3(0.0, 0.0, -1.0)
	_fwd = direction
	_range = float(def.get("range", 15.0))
	_pierce = int(def.get("pierce", 0))
	_spin_mode = str(def.get("spin", "point"))
	_spin_speed = float(def.get("spin_speed", 0.0))
	_build_visual()
	var speed: float = manager.call("projectile_speed_of", weapon_id) if manager != null else float(def.get("speed", 20.0))
	_range = float(overrides.get("range", _range))
	lob_distance = float(overrides.get("lob_distance", lob_distance)) # charged throws land where the arc preview showed
	speed = float(overrides.get("speed", speed))
	if manager != null and not launched and bool(manager.call("auto_tracks", weapon_id)) and (kind == "lob" or kind == "scatter" or kind == "boomerang"):
		var reach := float(def.get("range", 10.0))
		var dist_to := _lock_direction(reach)
		if dist_to > 0.0 and kind != "boomerang":
			lob_distance = clampf(dist_to, 2.0, reach) # same lob arc, landing on the locked enemy
	match kind:
		"bolt":
			_gravity = float(overrides.get("gravity", def.get("gravity", 0.0)))
			_vel = direction * speed
			if bool(overrides.get("t7", false)):
				_setup_throw7(speed)
			elif _gravity > 0.0 and not bool(overrides.get("no_loft", false)): # loft it so the arc comes back down to launch height at the aimed distance
				var d := lob_distance if lob_distance > 0.0 else minf(_range, 12.0)
				_vel.y = 0.5 * _gravity * (d / maxf(speed, 0.1))
			if manager != null and bool(manager.call("auto_tracks", weapon_id)):
				_start_homing()
		"boomerang":
			_duration = maxf(float(def.get("curve_time", 1.0)), 0.1)
			_leg_fwd = direction
		"lob":
			var dist := lob_distance if lob_distance > 0.0 else _range
			var ang := deg_to_rad(float(def.get("lob_angle", 38.0)))
			var v := sqrt(maxf(dist, 1.0) * LOB_GRAVITY / maxf(sin(2.0 * ang), 0.1))
			var pm: float = float(manager.get("projectile_speed_multiplier")) * float(manager.call("thrown_scale_of", weapon_id)) if manager != null else 1.0
			_gravity = LOB_GRAVITY * pm * pm # faster projectiles keep the same arc, just flown quicker
			_vel = (direction * cos(ang) + Vector3.UP * sin(ang)) * v * pm
			_fuse = float(manager.call("fuse_of", weapon_id)) if manager != null else 1.6
			_apply_grenade_rules()
			_spin_mode = "tumble"
			_spin_speed = 9.0
			if not bool(def.get("impact", false)) and str(def.get("kind", "")) != "scatter":
				_blink = OmniLight3D.new()
				_blink.light_color = _color
				_blink.omni_range = 2.2
				_blink.light_energy = 0.0
				add_child(_blink)
	_start = global_position
	_leg_origin = global_position
	set_deferred("_start", global_position)
	set_deferred("_leg_origin", global_position)
	_orient()

func _build_visual() -> void:
	_spin = Node3D.new()
	add_child(_spin)
	var pm := str(def.get("projectile_model", "self"))
	var c2: Color = manager.call("strip_color", weapon_id, 1) if manager != null else _color
	var energy: float = manager.call("strip_energy") if manager != null else 3.0
	if pm == "self" and manager != null and manager.has_method("build_model"):
		_model = manager.call("build_model", weapon_id) # thrown copy in the held weapon's rarity
	else:
		_model = Models.build(weapon_id if pm == "self" else pm, _color, c2, energy)
	_spin.add_child(_model)
	var bb := Models.bounds(_model)
	var centre := bb.get_center()
	if pm == "self" and str(def.get("kind", "")) != "pellets":
		_model.scale = Vector3.ONE * VISUAL_SCALE
	match _spin_mode:
		"disc": # lies flat and spins around the vertical
			_model.rotation.x = -PI * 0.5
			_model.position = -(_model.basis * centre)
		"tumble": # end over end around its own middle
			_model.position = -(_model.basis * centre)
		_: # point first: the model's +Y follows the flight line
			_model.rotation.x = -PI * 0.5
			_model.position = -(_model.basis * Vector3(centre.x, centre.y, centre.z))
	if bool(manager.get("enable_weapon_light_strips")) if manager != null else true:
		var glow := OmniLight3D.new()
		glow.light_color = _color
		glow.light_energy = 0.9
		glow.omni_range = 2.4
		glow.shadow_enabled = false
		add_child(glow)
		_add_trail()

## A soft neon streak behind the projectile (two crossed, fading ribbons along the flight line).
func _add_trail() -> void:
	var speed := float(def.get("speed", 18.0))
	var length := clampf(speed * 0.045, 0.5, 3.2)
	var mat := ShaderMaterial.new()
	mat.shader = _trail_shader()
	mat.set_shader_parameter("tint", Vector3(_color.r, _color.g, _color.b))
	for i in 2:
		var mi := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.16 if bool(def.get("gun", false)) else 0.3, length)
		qm.material = mat
		mi.mesh = qm
		mi.rotation = Vector3(-PI * 0.5, 0.0, 0.0) # ribbon lies along the root's Z (behind the projectile)
		mi.rotate_object_local(Vector3.UP, float(i) * PI * 0.5) # second ribbon crosses the first
		mi.position = Vector3(0.0, 0.0, length * 0.5)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

static var _trail_sh: Shader
static func _trail_shader() -> Shader:
	if _trail_sh == null:
		_trail_sh = Shader.new()
		_trail_sh.code = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform vec3 tint = vec3(0.2, 0.9, 1.0);
void fragment() {
	float x = 1.0 - abs(UV.x - 0.5) * 2.0;
	float fade = 1.0 - UV.y; // 1 at the projectile, 0 at the tail
	ALBEDO = tint * 2.2;
	ALPHA = clamp(pow(x, 2.5) * fade * fade, 0.0, 1.0);
}
"""
	return _trail_sh

func _orient() -> void:
	var v := _vel if _vel.length_squared() > 0.01 else direction
	if kind == "boomerang" or _spin_mode == "disc":
		v.y = 0.0
	if v.length_squared() < 0.0001:
		return
	var up := Vector3.UP if absf(v.normalized().y) < 0.98 else Vector3.RIGHT
	global_transform = Transform3D(Basis.looking_at(v.normalized(), up), global_position)

func _process(delta: float) -> void:
	if _done or delta <= 0.0:
		return
	match kind:
		"zone":
			_process_zone(delta)
		"boomerang":
			_process_boomerang(delta)
		"lob":
			_process_lob(delta)
		_:
			_process_bolt(delta)

# ---------------------------------------------------------------- bolt

## Spawn point used before the manager has placed the projectile (it sets global_position after _ready).
func _spawn_point() -> Vector3:
	var th := thrower as Node3D
	return th.global_position + Vector3(0.0, 1.25, 0.0) if th != null and is_instance_valid(th) else global_position

## Closest living enemy within `reach` (+ manager.homing_range_tolerance) of the thrower; in front of `fwd` preferred (behind costs extra distance).
func _find_home(fwd: Vector3, reach: float) -> Node3D:
	var from := _spawn_point()
	var rng := reach + float(manager.get("homing_range_tolerance"))
	var f := Vector3(fwd.x, 0.0, fwd.z)
	f = f.normalized() if f.length_squared() > 0.0001 else Vector3(0.0, 0.0, -1.0)
	var best: Node3D = null
	var best_score := INF
	for n in get_tree().get_nodes_in_group("blade_target"):
		var t := n as Node3D
		if t == null or t == thrower or not is_instance_valid(t) or t.get("alive") == false or not t.has_method("get_hit_center") or _hit_ids.has(t.get_instance_id()):
			continue
		var d: Vector3 = (t.call("get_hit_center") as Vector3) - from
		var dist := d.length()
		if dist > rng or dist < 0.05:
			continue
		var ahead := Vector3(d.x, 0.0, d.z).normalized().dot(f)
		var score := dist + (1.0 - ahead) * 4.0
		if score < best_score:
			best_score = score
			best = t
	return best

## Lock-on for aimed-at-launch throws (grenades, caltrops, boomerang): turns `direction` toward the closest enemy in reach.
## Returns the flat distance to it, or -1 when nothing is locked.
func _lock_direction(reach: float) -> float:
	var h := _find_home(direction, reach)
	if h == null:
		return -1.0
	var to: Vector3 = (h.call("get_hit_center") as Vector3) - _spawn_point()
	var flat := Vector3(to.x, 0.0, to.z)
	if flat.length() < 0.5:
		return -1.0
	direction = flat.normalized()
	_fwd = direction
	return flat.length()

## Bolt throws (the 10 melee throwables): lock onto the closest enemy within the throw's own range. Straight throws fly at it at
## their normal speed; arced throws (tomahawk, javelin, bolas) keep their arc and are re-aimed every frame so it lands on the target.
func _start_homing() -> void:
	var reach := float(overrides.get("dist", _range))
	_home = _find_home(_vel, reach)
	if _home == null:
		return
	_home_limit = reach + float(manager.get("homing_range_tolerance")) * 2.0
	_home_gravity = _gravity
	_home_straight = _straight_until
	var sh := Vector2(_vel.x, _vel.z).length()
	_home_speed = _vel.length() # same flight speed as the un-locked throw
	if _gravity > 0.0 and _straight_until < 0.0 and bool(overrides.get("t7", false)):
		_arc_mode = true
		_lock_g = _gravity
		_lock_sh = maxf(sh, 0.1)
		_lock_t0 = maxf(float(overrides.get("time", 0.65)), 0.05)
		_steer_arc(_spawn_point()) # not placed yet during _ready
	else:
		_gravity = 0.0
		_straight_until = -1.0
		_vel = ((_home.call("get_hit_center") as Vector3) - _spawn_point()).normalized() * _home_speed

## Arc lock: constant horizontal speed, same arc height as the un-locked throw (gravity scaled with flight time), velocity solved
## every frame so the arc ends on the target.
func _steer_arc(from: Vector3) -> void:
	var to: Vector3 = (_home.call("get_hit_center") as Vector3) - from
	var flat := Vector3(to.x, 0.0, to.z)
	var d := flat.length()
	if d < 0.9: # too close to re-aim: let it finish the arc it is on
		return
	var t := maxf(d / _lock_sh, 0.08)
	if not _lock_init: # arc height is fixed at launch (gravity scaled with the launch flight time); later frames only re-aim
		_lock_init = true
		_lock_g = _lock_g * (_lock_t0 / t) * (_lock_t0 / t)
	_gravity = _lock_g
	var hv := flat.normalized() * _lock_sh
	_vel = Vector3(hv.x, to.y / t + 0.5 * _gravity * t, hv.z)

func _drop_home() -> void:
	_home = null
	_arc_mode = false
	_gravity = _home_gravity
	_straight_until = _home_straight

func _steer_home(delta: float) -> void:
	if _home == null:
		return
	if _travel >= _home_limit: # missed: no more steering, it finishes the plain flight
		_drop_home()
		return
	if not is_instance_valid(_home) or _home.get("alive") == false or _hit_ids.has(_home.get_instance_id()):
		_home = _find_home(_vel, _home_limit - _travel)
		if _home == null:
			_drop_home()
			return
	if _arc_mode:
		_steer_arc(global_position)
		return
	var cur := _vel.normalized()
	var want := ((_home.call("get_hit_center") as Vector3) - global_position).normalized()
	var ang := cur.angle_to(want)
	var axis := cur.cross(want)
	if ang > 0.001 and axis.length_squared() > 0.000001:
		cur = cur.rotated(axis.normalized(), minf(ang, float(manager.get("homing_turn_rate")) * delta))
	_vel = cur * _home_speed

func _process_bolt(delta: float) -> void:
	_steer_home(delta)
	var prev := global_position
	_vel.y -= _gravity * delta
	var next := prev + _vel * delta
	var wall := _ray(prev, next)
	if not wall.is_empty():
		next = wall["position"]
	_strike_along(prev, next)
	if _done:
		return
	global_position = next
	_travel += prev.distance_to(next)
	_spin_step(delta)
	_orient()
	if _straight_until > 0.0 and _travel >= _straight_until: # 7.1: past its range it drops off
		_gravity = _drop_g
		_straight_until = -1.0
	if not wall.is_empty():
		if weapon_id == "bolas" and bool(overrides.get("t7", false)):
			_bolas_burst(next, null)
			if _done:
				return
		_stick(wall)
	elif _travel >= _range:
		_fade_out()

func _spin_step(delta: float) -> void:
	match _spin_mode:
		"disc":
			_spin.rotation.y += _spin_speed * delta
		"tumble":
			_spin.rotation.x -= _spin_speed * delta

## Hits every living target whose centre lies within HIT_RADIUS of this frame's path, nearest first.
func _strike_along(a: Vector3, b: Vector3) -> void:
	var seg := b - a
	var len2 := seg.length_squared()
	var found: Array = []
	for n in get_tree().get_nodes_in_group("blade_target"):
		var t := n as Node3D
		if t == null or t.get("alive") == false or _hit_ids.has(t.get_instance_id()) or not t.has_method("get_hit_center"):
			continue
		var c: Vector3 = t.call("get_hit_center")
		var u := clampf((c - a).dot(seg) / len2, 0.0, 1.0) if len2 > 0.000001 else 0.0
		var closest := a + seg * u
		var off := c - closest
		var head := false
		if bool(def.get("headshots", false)) and manager != null and manager.get("special_handler") != null:
			var sp: Object = (manager.get("special_handler") as Node).get("specials")
			if sp != null:
				var hz: Vector4 = sp.call("head_zone", t)
				var hc := Vector3(hz.x, hz.y, hz.z)
				var hu := clampf((hc - a).dot(seg) / len2, 0.0, 1.0) if len2 > 0.000001 else 0.0
				if (a + seg * hu).distance_to(hc) <= hz.w:
					head = true
					u = hu
		if head or (Vector2(off.x, off.z).length() <= HIT_RADIUS * float(manager.get("projectile_hit_radius_multiplier")) * float(def.get("hit_radius_scale", 1.0)) and absf(off.y) <= 1.3):
			found.append({"t": t, "u": u, "head": head})
	if found.is_empty():
		return
	found.sort_custom(func(x, y): return float(x["u"]) < float(y["u"]))
	for f in found:
		var t: Node3D = f["t"]
		if _done:
			return
		if not is_instance_valid(t):
			continue
		_hit_ids[t.get_instance_id()] = true
		var at := a + seg * float(f["u"])
		if kind == "lob":
			global_position = at
			if bool(f.get("head", false)) and float(def.get("headshot_impact", 0.0)) > 0.0: # launcher headshot: extra impact hit first
				var base_dmg: float = manager.call("damage_of", weapon_id)
				manager.call("_deal", weapon_id, t, float(def["headshot_impact"]) * base_dmg / maxf(float(def.get("damage", 1.0)), 0.01), {"tier": str(def.get("tier", "")), "headshot": true})
			_detonate(at)
			return
		var flat := Vector3(_vel.x, 0.0, _vel.z)
		if kind == "boomerang" and not _returning:
			_bounce_hit = true
			_last_bounced = t.get_instance_id()
		if bool(def.get("tether", false)) and is_instance_valid(thrower):
			fx_tether(get_parent(), thrower, t, _color, 0.45)
		fx_spark(get_parent(), at, _color, 10)
		var hb := blast
		if bool(f.get("head", false)):
			hb = blast.duplicate()
			hb["headshot"] = true
		manager.call("projectile_hit", weapon_id, t, flat.normalized() if flat.length_squared() > 0.0001 else _fwd,
			_travel + a.distance_to(at), thrower, hb)
		if _throw7_after_hit(t, at):
			return
		if _pierce <= 0:
			global_position = at
			_finish()
			return
		_pierce -= 1

func _stick(wall: Dictionary) -> void:
	_done = true
	fx_spark(get_parent(), wall["position"], _color, 8)
	if bool(def.get("gun", false)) or str(def.get("projectile_model", "self")) in ["tracer", "pellet"]:
		queue_free()
		return
	# Thrown weapons stay lodged where they struck for a moment, then fade.
	global_position = (wall["position"] as Vector3) - _vel.normalized() * 0.12
	_fade_out(1.4)

func _fade_out(hold: float = 0.0) -> void:
	_done = true
	var tw := create_tween()
	if hold > 0.0:
		tw.tween_interval(hold)
	tw.tween_property(self, "scale", Vector3.ONE * 0.05, 0.18)
	tw.tween_callback(queue_free)

func _finish() -> void:
	_done = true
	queue_free()

# ---------------------------------------------------------------- boomerang

## Boomerang (Dec 16): it flies one curve "leg": `range` metres out in `curve_time` seconds (about 1 s), bowing out to
## `curve_side` (left on a click, right on a hold) by `curve_width` metres. If it strikes an enemy on its path, the leg resets
## from there and it curves the other way, again and again while it keeps hitting enemies (no homing: only what lies on
## its path). A leg that hits nothing, a wall, or max_bounces sends it back to the thrower, hitting what it passes.
func _process_boomerang(delta: float) -> void:
	var prev := global_position
	var next: Vector3
	if _returning:
		var home := _start
		if is_instance_valid(thrower):
			home = thrower.global_position + Vector3(0.0, _start.y - thrower.global_position.y, 0.0)
		var to := home - prev
		var spd := _range / maxf(_duration, 0.1) * float(def.get("return_speed_scale", 1.3))
		if to.length() <= maxf(spd * delta, 0.7):
			_finish()
			return
		next = prev + to.normalized() * spd * delta
	else:
		_u = minf(_u + delta / maxf(_duration, 0.1), 1.0)
		var side := Vector3(-_leg_fwd.z, 0.0, _leg_fwd.x) * curve_side
		next = _leg_origin + _leg_fwd * (_range * _u) + side * (sin(PI * _u) * float(def.get("curve_width", 3.0)))
	var wall := _ray(prev, next)
	if not wall.is_empty():
		fx_spark(get_parent(), wall["position"], _color, 10)
		if _returning:
			_fade_out()
			return
		next = wall["position"]
		_start_return()
	_vel = (next - prev) / delta
	_bounce_hit = false
	_strike_along(prev, next)
	if _done:
		return
	global_position = next
	_travel += prev.distance_to(next)
	_spin_step(delta)
	_orient()
	if _returning:
		return
	if _bounce_hit:
		_bounces += 1
		if _bounces > int(def.get("max_bounces", 12)):
			_start_return()
			return
		# Reset the range from here and curve the other way, carrying on in the direction it was flying.
		var heading := Vector3(_vel.x, 0.0, _vel.z)
		_leg_fwd = heading.normalized() if heading.length_squared() > 0.0001 else _leg_fwd
		_leg_origin = global_position
		curve_side = -curve_side
		_u = 0.0
		_hit_ids.clear()
		_hit_ids[_last_bounced] = true # don't re-hit the enemy it just bounced off on the very next frame
	elif _u >= 1.0:
		_start_return()

func _start_return() -> void:
	_returning = true
	_hit_ids.clear() # the way back can hit enemies again (no more bounces)

# ---------------------------------------------------------------- lobbed ordnance

func _process_lob(delta: float) -> void:
	var prev := global_position
	var scatter := str(def.get("kind", "")) == "scatter"
	if not _rest:
		_vel.y -= _gravity * delta
		var next := prev + _vel * delta
		var wall := _ray(prev, next)
		if bool(def.get("impact", false)):
			_strike_along(prev, next if wall.is_empty() else wall["position"])
			if _done:
				return
		if not wall.is_empty():
			var n: Vector3 = wall["normal"]
			global_position = (wall["position"] as Vector3) + n * 0.06
			if bool(def.get("impact", false)):
				_detonate(global_position)
				return
			if scatter and n.y > 0.5:
				_scatter_caltrops(global_position)
				return
			if _on_surface_hit(n):
				return
			_vel = _vel.bounce(n) * 0.38
			if n.y > 0.5:
				_vel.x *= 0.6
				_vel.z *= 0.6
				if _vel.length() < 1.2:
					_rest = true
					_vel = Vector3.ZERO
		else:
			global_position = next
		_spin.rotation.x -= _spin_speed * delta * clampf(_vel.length() / 6.0, 0.0, 1.0)
		if global_position.y < _start.y - 30.0:
			queue_free()
			return
	if weapon_id == "incendiary_grenade" and not launched:
		_ignite_smoke_near(global_position, 0.0)
	if weapon_id == "pipe_bomb" and not launched:
		_pipe_beeps(delta)
	if scatter or bool(def.get("impact", false)):
		return
	if _fuse_waits and not _armed:
		return
	_fuse -= delta
	if _blink != null: # the strip blinks faster as the fuse runs down
		var total: float = manager.call("fuse_of", weapon_id)
		var rate := lerpf(22.0, 5.0, clampf(_fuse / maxf(total, 0.05), 0.0, 1.0))
		_blink.light_energy = 2.2 * (0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.001 * rate * TAU * 0.25))
	if _fuse <= 0.0:
		_detonate(global_position)

func _detonate(at: Vector3) -> void:
	if _done:
		return
	_done = true
	var parent := get_parent() as Node3D
	var radius: float = manager.call("radius_of", weapon_id)
	if weapon_id == "pipe_bomb":
		var r := _rules()
		if r != null:
			r.call("pipe_self_damage", thrower, at, radius)
	if weapon_id == "incendiary_grenade":
		_ignite_smoke_near(at, radius)
	match str(def.get("effect", "explode")):
		"trap":
			_scatter_caltrops(at)
			return
		"explode":
			manager.call("explode", weapon_id, parent, at, thrower)
			fx_explosion(parent, at, radius, _color)
		"flash":
			manager.call("explode", weapon_id, parent, at, thrower)
			fx_flash(parent, at, radius)
		"smoke":
			_become_zone("smoke", at)
			return
		"fire":
			fx_explosion(parent, at, radius * 0.45, Color(1.0, 0.5, 0.1))
			_become_zone("fire", at)
			return
	queue_free()

func _become_zone(effect: String, at: Vector3) -> void:
	_done = true
	var z: Node3D = (get_script() as GDScript).new()
	z.set("manager", manager)
	z.set("weapon_id", weapon_id)
	z.set("def", def)
	z.set("kind", "zone")
	z.set("thrower", thrower)
	z.set("zone_effect", effect)
	z.set("zone_radius", manager.call("radius_of", weapon_id))
	z.set("zone_time", float(def.get("zone_time", 4.0)))
	get_parent().add_child(z)
	# Settle onto the floor under the burst point.
	var floor_hit := _ray(at + Vector3(0.0, 0.3, 0.0), at - Vector3(0.0, 4.0, 0.0))
	z.global_position = (floor_hit["position"] as Vector3) + Vector3(0.0, 0.02, 0.0) if not floor_hit.is_empty() else at
	queue_free()

# ---------------------------------------------------------------- zones

func _build_zone() -> void:
	_tick = 0.05
	match zone_effect:
		"fire":
			_zone_ring(Color(1.0, 0.45, 0.05), 0.5)
			var fire := _particles(int(70.0 * zone_radius), 0.9, Vector3(0.0, 2.4, 0.0), zone_radius * 0.85)
			fire.color_ramp = _ramp([Color(1.0, 0.95, 0.5, 0.0), Color(1.0, 0.7, 0.15, 0.9), Color(1.0, 0.25, 0.02, 0.7), Color(0.25, 0.05, 0.02, 0.0)])
			fire.scale_amount_min = 0.5
			fire.scale_amount_max = 1.4
			fire.mesh = _puff_mesh(0.42, true)
			var embers := _particles(24, 1.6, Vector3(0.0, 3.6, 0.0), zone_radius * 0.8)
			embers.color_ramp = _ramp([Color(1.0, 0.8, 0.3, 1.0), Color(1.0, 0.3, 0.05, 0.0)])
			embers.mesh = _puff_mesh(0.05, true)
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.5, 0.12)
			l.light_energy = 3.0
			l.omni_range = zone_radius * 2.4
			l.position.y = 0.8
			l.name = "ZoneLight"
			add_child(l)
		"smoke":
			add_to_group("grenade_smoke_zone")
			_zone_ring(_color, 0.25)
			var smoke := _particles(int(46.0 * zone_radius), 3.2, Vector3(0.0, 0.5, 0.0), zone_radius * 0.8)
			smoke.color_ramp = _ramp([Color(0.55, 0.75, 0.6, 0.0), Color(0.5, 0.62, 0.55, 0.55), Color(0.4, 0.46, 0.44, 0.45), Color(0.3, 0.33, 0.32, 0.0)])
			smoke.scale_amount_min = 1.6
			smoke.scale_amount_max = 3.2
			smoke.mesh = _puff_mesh(0.9, false)
			smoke.initial_velocity_max = 0.8
		"trap":
			zone_radius = float(def.get("mini_radius", def.get("radius", 0.7)))
			_uses = 2
			var m := Models.build("caltrop", _color, _color, float(manager.call("strip_energy")))
			m.rotation.y = randf() * TAU
			add_child(m)

func _process_zone(delta: float) -> void:
	zone_time -= delta
	if zone_time <= 0.0:
		_done = true
		_release_hidden()
		for c in get_children():
			if c is CPUParticles3D:
				(c as CPUParticles3D).emitting = false
		var tw := create_tween()
		var l := get_node_or_null("ZoneLight") as OmniLight3D
		if l != null:
			tw.tween_property(l, "light_energy", 0.0, 0.6)
		else:
			tw.tween_interval(0.6)
		tw.tween_interval(2.6 if zone_effect == "smoke" else 0.6)
		tw.tween_callback(queue_free)
		return
	var l2 := get_node_or_null("ZoneLight") as OmniLight3D
	if l2 != null:
		l2.light_energy = 2.6 + sin(Time.get_ticks_msec() * 0.021) * 0.5 + randf() * 0.5
	_tick -= delta
	if _tick > 0.0:
		return
	match zone_effect:
		"fire":
			_tick = float(def.get("zone_tick", 0.5))
			manager.call("zone_tick", weapon_id, global_position, zone_radius, true)
		"smoke":
			_tick = 0.1
			manager.call("zone_tick", weapon_id, global_position, zone_radius, false)
			_conceal()
		"trap":
			_tick = 0.1
			var caught: Array = manager.call("zone_tick", weapon_id, global_position, zone_radius, true)
			if not caught.is_empty():
				fx_spark(get_parent(), global_position + Vector3(0.0, 0.2, 0.0), _color, 8)
				_tick = 0.8
				_uses -= 1
				if _uses <= 0:
					_done = true
					queue_free()

# ---------------------------------------------------------------- grenade rules (WeaponSpecials "Grenade Rules")

func _rules() -> Node:
	if manager == null:
		return null
	var h: Variant = manager.get("special_handler")
	return (h as Node).get("specials") as Node if h is Node and is_instance_valid(h) else null

## Hand-thrown grenades: set up each one's own trigger. Launched ones keep "impact" (instant on contact).
func _apply_grenade_rules() -> void:
	var r := _rules()
	if r == null or launched:
		if launched and r != null and not bool(r.get("launcher_instant_activate")):
			def = def.duplicate()
			def["impact"] = false
		return
	match weapon_id:
		"frag_grenade":
			_fuse_waits = true
			_fuse = float(r.get("frag_fuse_after_floor_hit"))
		"dynamite":
			_fuse_waits = true
			_fuse = float(r.get("dynamite_fuse_after_floor_hit"))
		"incendiary_grenade":
			_fuse_waits = true
			_fuse = float(r.get("incendiary_fuse_duration"))
		"pipe_bomb":
			var total := float(r.get("pipe_bomb_fuse_duration"))
			_pipe_elapsed = clampf(total - float(overrides.get("fuse_left", total)), 0.0, total)
			_fuse = maxf(total - _pipe_elapsed, 0.01)
			_beep_t = float(r.call("pipe_beep_interval", _pipe_elapsed)) * 0.5
		"molotov":
			if not bool(r.get("molotov_explode_immediately")):
				def = def.duplicate()
				def["impact"] = false
		"flashbang":
			if bool(r.get("flashbang_explode_on_floor_touch")):
				_fuse_waits = true # goes off the instant it touches the floor (see _on_surface_hit)

## A hand-thrown grenade hits a surface (normal `n`). Returns true if it is finished handling this frame.
func _on_surface_hit(n: Vector3) -> bool:
	var r := _rules()
	if r == null or launched:
		return false
	var floor := n.y > 0.5
	match weapon_id:
		"flashbang":
			if floor and bool(r.get("flashbang_explode_on_floor_touch")):
				_detonate(global_position)
				return true
		"frag_grenade":
			if floor:
				_armed = true
		"incendiary_grenade":
			_armed = true
		"dynamite", "pipe_bomb":
			_armed = true
			var sticks := bool(r.get("dynamite_sticks_to_surface")) if weapon_id == "dynamite" else bool(r.get("pipe_bomb_sticks_to_surface"))
			if sticks:
				_stuck = true
				_rest = true
				_vel = Vector3.ZERO
				look_at(global_position + n, Vector3.UP if absf(n.y) < 0.95 else Vector3.RIGHT) # lies flat against what it hit
				return true
	return false

## Pipe bomb: beeps through its timer, faster after the threshold. (The timer itself is _fuse.)
func _pipe_beeps(delta: float) -> void:
	var r := _rules()
	if r == null:
		return
	_pipe_elapsed += delta
	_beep_t -= delta
	if _beep_t > 0.0:
		return
	_beep_t = float(r.call("pipe_beep_interval", _pipe_elapsed))
	var ap := AudioStreamPlayer3D.new()
	ap.stream = r.call("make_beep")
	ap.volume_db = float(r.get("pipe_bomb_beep_volume_db")) + 6.0
	ap.unit_size = 6.0
	add_child(ap)
	ap.finished.connect(ap.queue_free)
	ap.play()
	if _blink != null:
		_blink.light_energy = 4.0

## Caltrops: the bag bursts into mini caltrops spread over the caltrops radius; each slows + hurts what steps on it.
func _scatter_caltrops(at: Vector3) -> void:
	_done = true
	var r := _rules()
	var count := int(r.get("caltrops_mini_count")) if r != null else 10
	var spread: float = manager.call("radius_of", weapon_id)
	var mini := def.duplicate()
	mini["mini_radius"] = float(r.get("caltrops_mini_radius")) if r != null else 0.45
	for i in count:
		var z: Node3D = (get_script() as GDScript).new()
		z.set("manager", manager)
		z.set("weapon_id", weapon_id)
		z.set("def", mini)
		z.set("kind", "zone")
		z.set("thrower", thrower)
		z.set("zone_effect", "trap")
		z.set("zone_time", float(def.get("zone_time", 10.0)))
		get_parent().add_child(z)
		var ang := TAU * (float(i) + randf_range(-0.3, 0.3)) / float(maxi(count, 1))
		var dist := spread * sqrt(randf_range(0.04, 1.0)) # even spread over the disc
		var p := at + Vector3(cos(ang) * dist, 0.0, sin(ang) * dist)
		var floor_hit := _ray(p + Vector3(0.0, 0.8, 0.0), p - Vector3(0.0, 3.0, 0.0))
		z.global_position = (floor_hit["position"] as Vector3) + Vector3(0.0, 0.02, 0.0) if not floor_hit.is_empty() else p
	fx_spark(get_parent(), at + Vector3(0.0, 0.2, 0.0), _color, 18, 3.0)
	queue_free()

## Smoke cloud: enemies inside can't be targeted (out of "blade_target"); the player inside can't be hurt.
func _conceal() -> void:
	var r := _rules()
	if r != null and not bool(r.get("smoke_blocks_hits")):
		return
	var c := global_position
	var inside := func(n: Node3D) -> bool:
		return Vector2(n.global_position.x - c.x, n.global_position.z - c.z).length() <= zone_radius
	for n in get_tree().get_nodes_in_group("blade_target"):
		var t := n as Node3D
		if t != null and t.get("alive") != false and inside.call(t) and not t.has_meta("smoke_hidden"):
			t.remove_from_group("blade_target")
			t.set_meta("smoke_hidden", true)
			_hidden[t.get_instance_id()] = t
	for id in _hidden.keys():
		var h: Node3D = _hidden[id]
		if not is_instance_valid(h):
			_hidden.erase(id)
		elif not inside.call(h) or h.get("alive") == false:
			_unhide(h)
			_hidden.erase(id)
	if is_instance_valid(thrower) and inside.call(thrower):
		var ph: Script = load("res://scripts/player_health.gd")
		ph.set("_invuln_until_msec", maxi(int(ph.get("_invuln_until_msec")), Time.get_ticks_msec() + 160))

func _unhide(t: Node3D) -> void:
	if is_instance_valid(t):
		t.remove_meta("smoke_hidden")
		if not t.is_in_group("blade_target"):
			t.add_to_group("blade_target")

func _release_hidden() -> void:
	for id in _hidden.keys():
		_unhide(_hidden[id])
	_hidden.clear()

## An incendiary touching a smoke cloud (point `at`, or its fire circle of `radius`) sets the cloud on fire.
func _ignite_smoke_near(at: Vector3, radius: float) -> void:
	var r := _rules()
	if r == null or not bool(r.get("ignite_smoke_on_contact")):
		return
	for n in get_tree().get_nodes_in_group("grenade_smoke_zone"):
		var z := n as Node3D
		if z == null or z == self or bool(z.get("_done")):
			continue
		if Vector2(z.global_position.x - at.x, z.global_position.z - at.z).length() <= float(z.get("zone_radius")) + radius:
			z.call("ignite", manager.call("get_archetype", "incendiary_grenade"))

## Smoke cloud catches fire: it turns into a fire zone of the same size (incendiary damage) for the time left.
func ignite(fire_def: Dictionary) -> void:
	if zone_effect != "smoke" or _done:
		return
	_release_hidden()
	remove_from_group("grenade_smoke_zone")
	for ch in get_children():
		if ch is CPUParticles3D:
			(ch as CPUParticles3D).emitting = false
			get_tree().create_timer(3.5).timeout.connect(ch.queue_free)
		elif ch is MeshInstance3D:
			ch.queue_free()
	weapon_id = "incendiary_grenade"
	def = fire_def
	zone_effect = "fire"
	zone_time = maxf(zone_time, float(fire_def.get("zone_time", 5.0)))
	_build_zone()
	fx_explosion(get_parent() as Node3D, global_position + Vector3(0.0, 0.6, 0.0), zone_radius * 0.6, Color(1.0, 0.5, 0.1))

func _exit_tree() -> void:
	_release_hidden()

# ---------------------------------------------------------------- category 7 throwing weapons

## Flight from WeaponSpecials.throw7_plan: reaches the aimed point in the tier's swing duration. 7.1 flies dead
## straight then drops off; 7.2 / 7.3 arc back down to the floor at the aimed point.
func _setup_throw7(_speed: float) -> void:
	var dist := float(overrides.get("dist", 6.0))
	var t := maxf(float(overrides.get("time", 0.65)), 0.05)
	var g := float(overrides.get("gravity", 0.0))
	_vel = direction * (dist / t)
	_range = 1000.0 # it ends on the floor or a wall, not by distance
	if bool(overrides.get("straight", false)):
		_gravity = 0.0
		_straight_until = dist
		_drop_g = float(overrides.get("drop_gravity", 22.0))
	else:
		_gravity = g
		_vel.y = (0.5 * g * t * t - float(overrides.get("launch_height", 1.25))) / t
	var r := _rules()
	if weapon_id == "tomahawk" and r != null:
		_ricochets = int(r.get("tomahawk_ricochets"))

## What a category 7 weapon does when it hits `t` at `at`. Returns true if it keeps flying (handled here).
func _throw7_after_hit(t: Node3D, at: Vector3) -> bool:
	if not bool(overrides.get("t7", false)):
		return false
	var r := _rules()
	match weapon_id:
		"tomahawk":
			if _ricochets > 0 and r != null:
				var reach := float(r.get("tomahawk_ricochet_radius_feet")) * float(r.get("feet_to_meters"))
				var best: Node3D = null
				var best_d := reach
				for n in get_tree().get_nodes_in_group("blade_target"):
					var o := n as Node3D
					if o == null or o == t or o.get("alive") == false or _hit_ids.has(o.get_instance_id()) or not o.has_method("get_hit_center"):
						continue
					var dd := (o.call("get_hit_center") as Vector3).distance_to(at)
					if dd <= best_d:
						best_d = dd
						best = o
				if best != null:
					_ricochets -= 1
					var to := (best.call("get_hit_center") as Vector3) - at
					var spd := maxf(Vector2(_vel.x, _vel.z).length(), 8.0)
					_vel = to.normalized() * spd
					_gravity = 0.0
					_straight_until = -1.0
					_range = _travel + to.length() + 1.5
					global_position = at
					return true
		"chakram", "throwing_club":
			if not _falling:
				_falling = true # pop up off the hit, then hurt whatever it falls onto
				_vel = Vector3(_vel.x, 0.0, _vel.z) * (float(r.get("chakram_bounce_forward_keep")) if r != null else 0.15)
				_vel.y = float(r.get("chakram_bounce_up_speed")) if r != null else 5.5
				_gravity = 14.0
				_straight_until = -1.0
				global_position = at
				return true
			if weapon_id == "throwing_club" and r != null:
				r.call("stun", t, float(r.get("throwing_club_stun_duration")))
			return true
		"bolas":
			_bolas_burst(at, t)
			return true
	return false

## Bolas: wraps everything within the base grenade radius, bosses too, for bolas_stun_duration.
func _bolas_burst(at: Vector3, direct: Node3D) -> void:
	var r := _rules()
	if r == null or _done:
		return
	_done = true
	var radius := float(r.call("grenade_radius", "frag_grenade"))
	for n in get_tree().get_nodes_in_group("blade_target"):
		var o := n as Node3D
		if o == null or o.get("alive") == false:
			continue
		if Vector2(o.global_position.x - at.x, o.global_position.z - at.z).length() > radius:
			continue
		if o != direct and not _hit_ids.has(o.get_instance_id()):
			_hit_ids[o.get_instance_id()] = true
			manager.call("projectile_hit", weapon_id, o, (o.global_position - at).normalized(), _travel, thrower, blast)
		if is_instance_valid(o):
			r.call("stun", o, float(r.get("bolas_stun_duration")))
	fx_spark(get_parent(), at + Vector3(0.0, 0.3, 0.0), _color, 24, 5.0)
	global_position = at
	_fade_out(0.6)

func _zone_ring(col: Color, alpha: float) -> void:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2.ONE * zone_radius * 2.0
	var mat := ShaderMaterial.new()
	mat.shader = _ring_shader()
	mat.set_shader_parameter("tint", Vector3(col.r, col.g, col.b))
	mat.set_shader_parameter("progress", 1.0)
	mat.set_shader_parameter("strength", alpha)
	mat.set_shader_parameter("fill", 0.35)
	qm.material = mat
	mi.mesh = qm
	mi.rotation.x = -PI * 0.5
	mi.position.y = 0.03
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _particles(amount: int, lifetime: float, gravity: Vector3, spread_radius: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = maxi(amount, 4)
	p.lifetime = lifetime
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = spread_radius
	p.direction = Vector3.UP
	p.spread = 40.0
	p.initial_velocity_min = 0.2
	p.initial_velocity_max = 1.4
	p.gravity = gravity
	p.scale = Vector3(1.0, 0.25, 1.0)
	p.position.y = 0.25
	add_child(p)
	return p

static func _ramp(cols: Array) -> Gradient:
	var g := Gradient.new()
	var offs := PackedFloat32Array()
	var pc := PackedColorArray()
	for i in cols.size():
		offs.append(float(i) / float(maxi(cols.size() - 1, 1)))
		pc.append(cols[i])
	g.offsets = offs
	g.colors = pc
	return g

static var _puff_tex: GradientTexture2D
static func _puff_mesh(size: float, additive: bool) -> QuadMesh:
	if _puff_tex == null:
		_puff_tex = GradientTexture2D.new()
		_puff_tex.fill = GradientTexture2D.FILL_RADIAL
		_puff_tex.fill_from = Vector2(0.5, 0.5)
		_puff_tex.fill_to = Vector2(0.5, 0.0)
		_puff_tex.gradient = _ramp([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.0)])
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _puff_tex
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	qm.material = mat
	return qm

# ---------------------------------------------------------------- world rays

## First solid between a and b (walls, floor, props). Characters are skipped; a solid that belongs to an enemy is skipped too
## (the enemy itself is hit through its hit centre instead).
func _ray(a: Vector3, b: Vector3) -> Dictionary:
	if not is_inside_tree() or a.distance_squared_to(b) < 0.0000001:
		return {}
	var space := get_world_3d().direct_space_state
	if space == null:
		return {}
	var exclude: Array[RID] = []
	for i in 5:
		var q := PhysicsRayQueryParameters3D.create(a, b)
		q.exclude = exclude
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return {}
		var col: Object = hit["collider"]
		if col is CharacterBody3D or _enemy_part(col):
			exclude.append(hit["rid"])
			continue
		return hit
	return {}

func _enemy_part(col: Object) -> bool:
	var n := col as Node
	while n != null:
		if n.is_in_group("blade_target"):
			return true
		n = n.get_parent()
	return false

# ================================================================= shared effects

static var _ring_sh: Shader
static func _ring_shader() -> Shader:
	if _ring_sh == null:
		_ring_sh = Shader.new()
		_ring_sh.code = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform float progress = 0.0;
uniform float strength = 1.0;
uniform float fill = 0.0;
uniform vec3 tint = vec3(0.2, 0.9, 1.0);
void fragment() {
	float r = length((UV - 0.5) * 2.0);
	float edge = mix(0.12, 0.96, progress);
	float ring = smoothstep(edge - 0.16, edge - 0.02, r) * (1.0 - smoothstep(edge, edge + 0.03, r));
	float inside = (1.0 - smoothstep(edge - 0.05, edge, r)) * fill * (0.55 + 0.45 * r);
	ALBEDO = tint * 2.4;
	ALPHA = clamp((ring + inside) * strength, 0.0, 1.0);
}
"""
	return _ring_sh

static var _arc_sh: Shader
static func _arc_shader() -> Shader:
	if _arc_sh == null:
		_arc_sh = Shader.new()
		_arc_sh.code = """shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;
uniform float progress = 0.0;
uniform float dir = 1.0;
uniform float half_angle = 1.22;
uniform float inner = 0.58;
uniform vec3 tint = vec3(1.0, 0.55, 0.28);
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float a = atan(p.x, -p.y);
	float head = dir * mix(-half_angle, half_angle, progress);
	float t = (head - a) * dir;
	float tail = max(half_angle * 0.85, 0.45);
	float mask = step(0.0, t) * (1.0 - smoothstep(0.0, tail, t)) * step(-half_angle - 0.03, a * dir);
	float ring = smoothstep(inner - 0.06, inner + 0.06, r) * (1.0 - smoothstep(0.84, 0.97, r));
	float rim = smoothstep(0.78, 0.9, r) * 0.6;
	ALBEDO = tint * (2.6 + rim * 2.0);
	ALPHA = clamp(ring * mask * (1.0 - progress * progress), 0.0, 1.0);
}
"""
	return _arc_sh

static var _streak_sh: Shader
static func _streak_shader() -> Shader:
	if _streak_sh == null:
		_streak_sh = Shader.new()
		_streak_sh.code = """shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;
uniform float progress = 0.0;
uniform float lash = 0.0;
uniform vec3 tint = vec3(0.2, 0.9, 1.0);
void fragment() {
	float y = 1.0 - UV.y; // 0 at the hand, 1 at the tip
	float x = abs(UV.x - 0.5 + lash * 0.22 * sin(y * 9.0 - progress * 14.0) * (1.0 - y * 0.4)) * 2.0;
	float head = progress * 1.3;
	float t = head - y;
	float mask = step(0.0, t) * (1.0 - smoothstep(0.0, 0.7, t));
	float core = pow(clamp(1.0 - x * mix(1.6, 3.2, lash), 0.0, 1.0), 2.0) * (0.45 + 0.55 * y);
	float tip = smoothstep(0.9, 1.0, y) * step(0.75, progress) * lash;
	ALBEDO = tint * 2.8;
	ALPHA = clamp((core * mask + tip) * (1.0 - progress * progress) * 1.5, 0.0, 1.0);
}
"""
	return _streak_sh

static func _flat_quad(parent: Node, size: Vector2, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = size
	qm.material = mat
	mi.mesh = qm
	mi.rotation.x = -PI * 0.5
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

## Energy trail of a melee swing, sized to the weapon's real hitbox (see manager.hitbox_of): a sweeping arc for slashes, a
## streak for thrusts and lashes. `roll` tilts an arc like the Laser Light Blade's; `dir_sign` is the swing direction.
static func fx_swing(parent: Node3D, origin: Vector3, facing: Vector3, hitbox: Dictionary, col: Color, roll: float = 0.0,
		dir_sign: float = 1.0, time: float = 0.28, lash: bool = false) -> void:
	if parent == null or not parent.is_inside_tree() or hitbox.is_empty():
		return
	var pivot := Node3D.new()
	parent.add_child(pivot)
	pivot.global_position = origin + facing * 0.3
	pivot.rotation.y = atan2(-facing.x, -facing.z)
	var mat := ShaderMaterial.new()
	var lin := col.srgb_to_linear()
	var reach := float(hitbox.get("reach", 2.4))
	match str(hitbox.get("shape", "arc")):
		"lane":
			mat.shader = _streak_shader()
			mat.set_shader_parameter("lash", 1.0 if lash else 0.0)
			var mi := _flat_quad(pivot, Vector2(maxf(float(hitbox.get("width", 0.8)), 0.5) * (2.4 if lash else 1.5), reach), mat)
			mi.position = Vector3(0.0, 0.0, -reach * 0.5)
		"circle":
			pivot.queue_free()
			return
		_:
			mat.shader = _arc_shader()
			pivot.rotation.z = roll
			mat.set_shader_parameter("dir", dir_sign)
			mat.set_shader_parameter("half_angle", deg_to_rad(float(hitbox.get("half_angle", 70.0))) * 1.05)
			mat.set_shader_parameter("inner", clampf(1.0 - 1.3 / maxf(reach, 1.0), 0.3, 0.72))
			_flat_quad(pivot, Vector2.ONE * (reach * 2.0 / 0.9), mat)
	mat.set_shader_parameter("tint", Vector3(lin.r, lin.g, lin.b))
	mat.set_shader_parameter("progress", 0.0)
	var tw := pivot.create_tween()
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("progress", v), 0.0, 1.0, maxf(time, 0.08)) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(pivot.queue_free)

## Expanding ground ring (sledgehammer shock, explosions).
static func fx_shock_ring(parent: Node3D, pos: Vector3, radius: float, col: Color, time: float = 0.42) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var mat := ShaderMaterial.new()
	mat.shader = _ring_shader()
	mat.set_shader_parameter("tint", Vector3(col.r, col.g, col.b))
	mat.set_shader_parameter("fill", 0.25)
	var mi := _flat_quad(parent, Vector2.ONE * radius * 2.0 / 0.96, mat)
	mi.global_position = pos + Vector3(0.0, 0.04, 0.0)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("progress", v), 0.0, 1.0, time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("strength", v), 1.4, 0.0, time).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)

static func fx_spark(parent: Node, pos: Vector3, col: Color, amount: int = 12, speed: float = 4.0) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = amount
	p.lifetime = 0.45
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0.0, -9.0, 0.0)
	p.color = Color(col.r, col.g, col.b, 1.0)
	p.color_ramp = _ramp([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	p.mesh = _puff_mesh(0.09, true)
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.get_tree().create_timer(1.0).timeout.connect(p.queue_free)

## Fireball, shock ring, shrapnel sparks, smoke and a light flash.
static func fx_explosion(parent: Node3D, pos: Vector3, radius: float, col: Color) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	fx_shock_ring(parent, Vector3(pos.x, pos.y - 0.02, pos.z), radius, col.lerp(Color(1.0, 0.7, 0.3), 0.5))
	var ball := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(1.0, 0.82, 0.45, 0.9)
	sm.material = mat
	ball.mesh = sm
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(ball)
	ball.global_position = pos + Vector3(0.0, 0.3, 0.0)
	ball.scale = Vector3.ONE * 0.3
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.7, 0.35).lerp(col, 0.3)
	light.light_energy = 9.0
	light.omni_range = radius * 2.6
	ball.add_child(light)
	var tw := ball.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ball, "scale", Vector3.ONE * radius * 1.1, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color", Color(1.0, 0.3, 0.05, 0.0), 0.34)
	tw.tween_property(light, "light_energy", 0.0, 0.4)
	tw.chain().tween_callback(ball.queue_free)
	fx_spark(parent, pos + Vector3(0.0, 0.3, 0.0), Color(1.0, 0.75, 0.3), 46, radius * 3.2)
	fx_spark(parent, pos + Vector3(0.0, 0.3, 0.0), col, 22, radius * 2.2)
	var smoke := CPUParticles3D.new()
	smoke.emitting = false
	smoke.one_shot = true
	smoke.explosiveness = 0.9
	smoke.amount = 18
	smoke.lifetime = 1.3
	smoke.spread = 180.0
	smoke.initial_velocity_min = 0.6
	smoke.initial_velocity_max = radius * 0.9
	smoke.gravity = Vector3(0.0, 1.2, 0.0)
	smoke.damping_min = 2.0
	smoke.damping_max = 3.0
	smoke.scale_amount_min = 1.0
	smoke.scale_amount_max = 2.2
	smoke.color_ramp = _ramp([Color(0.5, 0.4, 0.35, 0.0), Color(0.3, 0.28, 0.27, 0.55), Color(0.15, 0.15, 0.16, 0.0)])
	smoke.mesh = _puff_mesh(radius * 0.4, false)
	parent.add_child(smoke)
	smoke.global_position = pos + Vector3(0.0, 0.4, 0.0)
	smoke.emitting = true
	smoke.get_tree().create_timer(2.2).timeout.connect(smoke.queue_free)

## Blinding white burst of a flashbang.
static func fx_flash(parent: Node3D, pos: Vector3, radius: float) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	fx_shock_ring(parent, pos, radius, Color(0.8, 0.95, 1.0), 0.3)
	var light := OmniLight3D.new()
	light.light_color = Color(0.9, 0.97, 1.0)
	light.light_energy = 22.0
	light.omni_range = radius * 3.0
	parent.add_child(light)
	light.global_position = pos + Vector3(0.0, 0.6, 0.0)
	var tw := light.create_tween()
	tw.tween_property(light, "light_energy", 0.0, 0.5).set_ease(Tween.EASE_OUT)
	tw.tween_callback(light.queue_free)
	fx_spark(parent, pos + Vector3(0.0, 0.4, 0.0), Color(0.85, 0.97, 1.0), 40, radius * 2.6)

## A glowing line between two nodes for `time` seconds (harpoon line, kusarigama chain).
static func fx_tether(parent: Node, a: Node3D, b: Node3D, col: Color, time: float = 0.4) -> void:
	if parent == null or not parent.is_inside_tree() or a == null or b == null:
		return
	var mi := MeshInstance3D.new()
	var im := ImmediateMesh.new()
	mi.mesh = im
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 3.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_transform = Transform3D.IDENTITY
	var draw := func(_v: float) -> void:
		im.clear_surfaces()
		if not is_instance_valid(a) or not is_instance_valid(b):
			return
		var p0 := a.global_position + Vector3(0.0, 1.15, 0.0)
		var p1: Vector3 = b.call("get_hit_center") if b.has_method("get_hit_center") else b.global_position
		var side := (p1 - p0).cross(Vector3.UP).normalized() * 0.025
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for off in [side, Vector3.UP * 0.025]:
			var o: Vector3 = off
			for v in [p0 - o, p1 - o, p1 + o, p0 - o, p1 + o, p0 + o]:
				im.surface_add_vertex(v)
		im.surface_end()
	var tw := mi.create_tween()
	tw.tween_method(draw, 0.0, 1.0, time)
	tw.tween_callback(mi.queue_free)
