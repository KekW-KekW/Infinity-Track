extends "res://scripts/car_enemy_base.gd"
## Doom Car enemies (doom_car_1): original 2D billboard sprites (Sprite3D that always turns to face Space Nomad), drawn for this
## project in doom_sprites.gd. Every one has the same hit points (the car's enemy_hp, 2 by default) and shows no health bar.
##   Kind.CRAWLER  Slag Crawler: a low furnace beetle. Scuttles straight at you and bites after a short rear-up.
##   Kind.DRONE    Welder Drone: a hovering hazard-striped machine. Keeps its distance, strafes, fires a welding spark.
##   Kind.ACOLYTE  Cinder Acolyte: a slow hooded figure. Stops, raises both arms, throws an ember.
## They walk the map grid (doom_map.gd): a flow field from the car leads them round walls, and their own circle test keeps
## them out of walls, props and (for the two walkers) lava. Enemy-to-enemy collision, Data Chips, the hit flash and the
## Elements 1.5x rule all come from car_enemy_base.gd / the autoloads, unchanged.

const Sprites := preload("res://scripts/doom_sprites.gd")
const CheatState := preload("res://scripts/cheats.gd")

enum Kind { CRAWLER, DRONE, ACOLYTE }
enum State { DORMANT, CHASE, WINDUP, RECOVER }

const SHEETS := ["enemy_crawler", "enemy_drone", "enemy_acolyte"]
const F_A := 0
const F_B := 1
const F_ATTACK := 2
const F_DEAD1 := 3
const F_DEAD2 := 4

const SPRITE_SHADER := """shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D tex : source_color, filter_nearest;
uniform vec3 light = vec3(1.0);
uniform float min_light = 0.35;
uniform float flash = 0.0;
uniform float room_flash = 0.0;
uniform float glow_boost = 1.45; // Graphics Pass: brightness of the fullbright pixels (eyes, fire), feeds the bloom
uniform vec3 rim_color = vec3(1.0);
uniform float rim = 0.0; // Graphics Pass: 1 px outline tint on the sprite's edge, 0 = off
void vertex() {
	// upright billboard: always turned to the camera, never tilted
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz)), 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(normalize(cross(INV_VIEW_MATRIX[0].xyz, vec3(0.0, 1.0, 0.0))), 0.0), MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}
void fragment() {
	vec4 t = texture(tex, UV);
	if (t.a < 0.5) {
		discard;
	}
	float mx = max(t.r, max(t.g, t.b));
	float fullbright = smoothstep(0.58, 0.72, mx);
	vec3 l = max(light, vec3(min_light)) + vec3(1.0, 0.82, 0.55) * room_flash;
	vec3 col = mix(t.rgb * l, t.rgb * glow_boost, fullbright);
	if (rim > 0.0) {
		vec2 ts = 1.0 / vec2(textureSize(tex, 0));
		float nb = min(min(texture(tex, UV + vec2(ts.x, 0.0)).a, texture(tex, UV - vec2(ts.x, 0.0)).a), min(texture(tex, UV + vec2(0.0, ts.y)).a, texture(tex, UV - vec2(0.0, ts.y)).a));
		if (nb < 0.5) {
			col += rim_color * rim;
		}
	}
	ALBEDO = mix(col, vec3(1.7, 1.6, 1.4), flash);
}
"""

static var _shader: Shader

## ---- pushed by the car before add_child
var kind: int = Kind.CRAWLER
## The car (doom_car_1.gd): gives the map, the steering and the bolts.
var car: Node3D
var move_speed: float = 3.0
## Starts awake and hunting (the gem ambush); otherwise it waits until it sees Space Nomad or is hit.
var start_awake: bool = false
## Metres at which a waiting enemy notices Space Nomad (needs a clear sight line).
var wake_range: float = 17.0
var sprite_pixel_size: float = 0.03

## ---- per kind (set in _ready)
var attack_range: float = 1.8
var windup_time: float = 0.4
var recover_time: float = 0.8
var attack_cooldown: float = 1.0
var bolt_speed: float = 0.0
var hover_height: float = 0.0
## Hit shape for the shotgun pellets: an upright cylinder around get_hit_center().
var hit_radius: float = 0.6
var hit_half_height: float = 0.7

var state: int = State.DORMANT
var _sprite: Sprite3D
var _smat: ShaderMaterial
var _cd: float = 0.0
var _anim_t: float = 0.0
var _strafe: float = 1.0
var _strafe_t: float = 0.0
var _flash_tw: Tween
var _light_pos := Vector3(INF, INF, INF)
var _room_flash_v: float = -1.0

static func make_material(texture: Texture2D) -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SPRITE_SHADER
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("tex", texture)
	return m

## A billboard sprite showing frame `frame` of a sheet from doom_sprites.gd, feet at the node's origin.
static func make_sprite(sheet: String, pixel_size: float, frame: int = 0) -> Sprite3D:
	var s := Sprite3D.new()
	s.texture = Sprites.tex(sheet)
	s.hframes = Sprites.frames(sheet)
	s.frame = frame
	s.pixel_size = pixel_size
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	s.shaded = false
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.material_override = make_material(s.texture)
	s.position.y = s.texture.get_height() * pixel_size * 0.5
	return s

func _ready() -> void:
	bounds = Rect2(-1000.0, -1000.0, 2000.0, 2000.0) # the map grid, not a rectangle, keeps these enemies in
	spark_color = Color(2.4, 0.8, 0.2)
	match kind:
		Kind.DRONE:
			contact_damage = 8.0
			move_speed *= 1.15
			attack_range = 15.0
			windup_time = 0.5
			recover_time = 0.5
			attack_cooldown = 2.2
			bolt_speed = 12.0
			hover_height = 0.75
			sprite_pixel_size = 0.027
			hit_radius = 0.62
			hit_half_height = 0.62
			body_radius = 0.6
			body_height = 1.4
			spark_color = Color(0.5, 1.8, 2.4)
			_hit_offset = Vector3(0.0, hover_height + 0.86, 0.0)
		Kind.ACOLYTE:
			contact_damage = 12.0
			move_speed *= 0.6
			attack_range = 13.0
			windup_time = 0.75
			recover_time = 0.7
			attack_cooldown = 2.6
			bolt_speed = 8.5
			sprite_pixel_size = 0.028
			hit_radius = 0.52
			hit_half_height = 1.0
			body_radius = 0.5
			body_height = 2.0
			_hit_offset = Vector3(0.0, 1.05, 0.0)
		_:
			contact_damage = 10.0
			move_speed *= 1.25
			attack_range = 1.9
			windup_time = 0.35
			recover_time = 0.6
			attack_cooldown = 0.9
			sprite_pixel_size = 0.03
			hit_radius = 0.8
			hit_half_height = 0.62
			body_radius = 0.7
			body_height = 1.1
			_hit_offset = Vector3(0.0, 0.62, 0.0)
	_time = randf() * 5.0
	_strafe = 1.0 if randf() < 0.5 else -1.0
	child_entered_tree.connect(_on_child_entered)
	super._ready()
	if start_awake:
		state = State.CHASE

## No visible health: the EnemyHealthBars autoload parents a bar to every blade target, so hide it as it arrives.
func _on_child_entered(n: Node) -> void:
	if n is Node3D and String(n.name).begins_with("EnemyHealthBar"):
		(n as Node3D).visible = false

func _build_placeholder() -> void:
	_sprite = make_sprite(SHEETS[kind], sprite_pixel_size)
	_smat = _sprite.material_override as ShaderMaterial
	_rig.add_child(_sprite)
	_rig.position.y = hover_height

func _clamp_field() -> void:
	pass

func _body_push(offset: Vector3) -> void:
	var p := global_position + Vector3(offset.x, 0.0, offset.z)
	if car != null and not car.map.blocked(p, body_radius * 0.8, kind == Kind.DRONE):
		global_position = p

func _eye() -> Vector3:
	return global_position + _hit_offset

func _sees_player() -> bool:
	return car != null and _targetable() and car.map.los(global_position, _player_pos())

## Slides along walls: tries the full step, then each axis on its own.
func _move(dir: Vector3, speed: float, delta: float) -> bool:
	if car == null or dir.length_squared() < 0.0001:
		return false
	var air := kind == Kind.DRONE
	var step := dir.normalized() * speed * delta
	var r := body_radius * 0.8
	var p := global_position
	if not car.map.blocked(p + step, r, air):
		global_position = p + step
		return true
	if absf(step.x) > 0.0001 and not car.map.blocked(p + Vector3(step.x, 0.0, 0.0), r, air):
		global_position = p + Vector3(step.x, 0.0, 0.0)
		return true
	if absf(step.z) > 0.0001 and not car.map.blocked(p + Vector3(0.0, 0.0, step.z), r, air):
		global_position = p + Vector3(0.0, 0.0, step.z)
		return true
	return false

func _update_enemy(delta: float) -> void:
	if car == null:
		return
	# Perf: the shader values only change when the enemy moved / the muzzle flash changed, so skip the per-frame uniform writes.
	if global_position != _light_pos:
		_light_pos = global_position
		_smat.set_shader_parameter("light", car.map.light_at(_light_pos))
	if car.muzzle_light != _room_flash_v:
		_room_flash_v = car.muzzle_light
		_smat.set_shader_parameter("room_flash", _room_flash_v)
	_cd = maxf(_cd - delta, 0.0)
	if hover_height > 0.0:
		_rig.position.y = hover_height + sin(_time * 2.4) * 0.12
	var to_p := _flat_to_player()
	var dist := to_p.length()
	match state:
		State.DORMANT:
			_sprite.frame = F_A if fmod(_time, 1.6) < 0.8 else F_B
			if dist < wake_range and _sees_player():
				state = State.CHASE
		State.CHASE:
			var moved := false
			var sees := dist < 30.0 and _sees_player()
			match kind:
				Kind.CRAWLER:
					if dist <= attack_range and sees and _cd <= 0.0:
						_begin_windup()
					elif dist > attack_range * 0.75:
						moved = _move(car.steer(self, sees), move_speed, delta)
				Kind.ACOLYTE:
					if sees and dist <= attack_range and _cd <= 0.0:
						_begin_windup()
					elif not sees or dist > 6.0:
						moved = _move(car.steer(self, sees), move_speed, delta)
				Kind.DRONE:
					if sees and dist <= attack_range and _cd <= 0.0:
						_begin_windup()
					elif not sees or dist > 10.0:
						moved = _move(car.steer(self, sees), move_speed, delta)
					else:
						# hold the gap and circle
						_strafe_t -= delta
						if _strafe_t <= 0.0:
							_strafe_t = randf_range(1.2, 2.6)
							_strafe = -_strafe
						var side := Vector3(-to_p.z, 0.0, to_p.x).normalized() * _strafe
						var dir := side + (to_p.normalized() * (-0.9 if dist < 5.5 else 0.0))
						moved = _move(dir, move_speed * 0.8, delta)
						if not moved:
							_strafe = -_strafe
			if moved or kind == Kind.DRONE:
				_anim_t += delta
			_sprite.frame = F_A if fmod(_anim_t, 0.36) < 0.18 else F_B
		State.WINDUP:
			_sprite.frame = F_ATTACK
			if _t >= windup_time:
				_strike()
				state = State.RECOVER
				_t = 0.0
		State.RECOVER:
			_sprite.frame = F_ATTACK if _t < 0.12 else F_A
			if _t >= recover_time:
				state = State.CHASE
				_t = 0.0

func _begin_windup() -> void:
	state = State.WINDUP
	_t = 0.0
	if car != null:
		car.enemy_telegraph(self)

func _strike() -> void:
	_cd = attack_cooldown
	if kind == Kind.CRAWLER:
		if _targetable() and _flat_to_player().length() <= attack_range + 0.7 and _player_pos().y < 1.6 and _sees_player():
			hit_player.emit(self)
	elif car != null:
		var from := global_position + Vector3(0.0, hover_height + (0.5 if kind == Kind.DRONE else 2.1), 0.0)
		car.spawn_bolt(self, from, bolt_speed, contact_damage, kind == Kind.DRONE)

func _on_hit() -> void:
	if state == State.DORMANT:
		state = State.CHASE
	elif state == State.WINDUP and randf() < 0.5:
		state = State.RECOVER # flinch: the attack is thrown off
		_t = maxf(recover_time - 0.3, 0.0)

func _flash() -> void:
	if _flash_tw != null and _flash_tw.is_valid():
		_flash_tw.kill()
	_flash_tw = create_tween()
	_flash_tw.tween_method(func(v: float) -> void: _smat.set_shader_parameter("flash", v), 1.0, 0.0, 0.16)

func _die() -> void:
	alive = false
	remove_from_group("blade_target")
	_spark_burst(true)
	DataChips.on_enemy_defeated(self)
	defeated.emit(self)
	# falls where it stood and stays there as a wreck
	_sprite.frame = F_DEAD1
	var tw := create_tween()
	tw.tween_property(_rig, "position:y", 0.0, 0.18)
	tw.tween_callback(_settle)

func _settle() -> void:
	_sprite.frame = F_DEAD2
	if car != null:
		_smat.set_shader_parameter("light", car.map.light_at(global_position))
		_smat.set_shader_parameter("room_flash", 0.0)

func reset_to_idle() -> void:
	super.reset_to_idle()
	if alive and state != State.DORMANT:
		state = State.CHASE
