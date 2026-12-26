extends Node3D
## Melee charge animation for the tier 1-4 melee weapons. Visual only: it changes no damage, timing or input.
## weapon_archetype_combat.gd makes one of these, calls drive() every frame the attack button is held and stop() on release.
##
##  - Body:  Space Nomad coils for the swing on top of the hold stance (torso twists back, the weapon is drawn up and back,
##           the head stays on the target), and strains with a slight tremble once the charge is full.
##  - Blade: an energy sheath climbs the real held weapon from grip to tip as the charge builds (shader over the model's
##           own meshes), with a bright leading edge. Arcs crawl along it.
##  - Gather: streaks of energy are pulled in from around the player onto the weapon.
##  - Ready: a star glint snaps at the tip, a shock ripple runs across the floor ring, the blade turns white-hot, arcs
##           leap off it and embers rise from it for as long as the charge is held.
##  - Floor: a thin ring under the player fills clockwise with the charge.
## Colours come from the weapon (element / rarity colour passed to drive()).

@export_group("Brightness")
## Master brightness of the whole charge effect (blade energy, streaks, arcs, embers, glint, floor ring, light).
## 1.0 = the first Dec 23 look; the user asked for 35% less.
@export_range(0.0, 2.0, 0.05) var brightness: float = 0.65

@export_group("Timing")
## Nothing shows for this long after the button goes down, so a normal tap never flickers the effect.
@export var start_delay: float = 0.1
@export var fade_in_time: float = 0.08
## Fade after an early release / after a full charge is let go (the glow rides into the swing).
@export var fade_out_time: float = 0.1
@export var release_glow_time: float = 0.32
## Length of the ready pop (glint, floor shock, light spike).
@export var ready_flash_time: float = 0.38

@export_group("Body Wind-Up")
@export var body_windup_enabled: bool = true
## Seconds for the body to drop back out of the wind-up when the swing starts.
@export var body_release_time: float = 0.08
## Overall strength of the wind-up pose (1 = the angles below).
@export_range(0.0, 1.5, 0.05) var body_windup_strength: float = 1.0
## Wind-up pose per hold style (weapon_hold_poses.gd), in the character's own space (x = weapon side, y = up, z = forward):
##   twist / lean   torso twist toward the weapon side and torso lean (+ forward, - back), in degrees
##   upper / fore   where the weapon arm's upper arm and forearm point (left out = the hold stance keeps them)
##   weapon         where the weapon's long axis points (left out = as the hold stance aims it)
## Two-handed styles only move the torso, so both hands stay on the weapon.
@export var windup_poses: Dictionary = {
	"one_hand_blade": {"twist": 28.0, "lean": 3.0, "upper": Vector3(0.85, -0.02, -0.42), "fore": Vector3(-0.15, 0.9, -0.12), "weapon": Vector3(0.3, 0.6, -0.74)},
	"two_hand_heavy": {"twist": 30.0, "lean": -8.0},
	"polearm": {"twist": 34.0, "lean": 6.0},
	"polearm_forward": {"twist": 34.0, "lean": 6.0},
	"scythe": {"twist": 36.0, "lean": -4.0},
	"tonfa": {"twist": 30.0, "lean": 7.0, "upper": Vector3(0.45, -0.45, -0.77), "fore": Vector3(0.1, 0.3, 0.95)},
	"fist_guard": {"twist": 30.0, "lean": 7.0, "upper": Vector3(0.45, -0.45, -0.77), "fore": Vector3(0.1, 0.3, 0.95)},
	"claws": {"twist": 20.0, "lean": 11.0},
}
## Weapons whose wind-up differs from their hold style's (a thrusting sword is drawn straight back, point on the target).
@export var windup_weapon_overrides: Dictionary = {
	"rapier": {"twist": 34.0, "lean": 4.0, "upper": Vector3(0.5, -0.3, -0.81), "fore": Vector3(0.05, 0.28, 0.96), "weapon": Vector3(0.0, 0.06, 1.0)},
}
## Strain tremble once fully charged (degrees, cycles per second).
@export var strain_tremble_degrees: float = 0.9
@export var strain_tremble_hz: float = 21.0

@export_group("Blade Sheath")
## Brightness of the energy on the weapon, and how far the sheath stands off the surface (metres).
@export var sheath_energy: float = 2.4
@export var sheath_thickness: float = 0.012
## How white the hot parts get (0 = pure weapon colour).
@export_range(0.0, 1.0, 0.05) var hot_whiteness: float = 0.78

@export_group("Gather Streaks")
@export var gather_enabled: bool = true
@export var gather_per_second: float = 46.0
@export var gather_radius: float = 1.25
@export var gather_time: float = 0.34
@export var gather_width: float = 0.022
@export var gather_swirl_degrees: float = 70.0

@export_group("Arcs And Embers")
@export var arcs_enabled: bool = true
## Seconds between arc redraws (they flicker), arc ribbon width and how far ready arcs leap off the weapon (metres).
@export var arc_interval: float = 0.055
@export var arc_width: float = 0.016
@export var arc_leap: float = 0.34
@export var embers_per_second: float = 26.0
@export var ember_rise_speed: float = 0.95

@export_group("Ready Glint")
@export var glint_size: float = 1.5
@export var glint_idle_size: float = 0.34

@export_group("Floor Ring")
@export var ground_ring_enabled: bool = true
@export var ground_ring_radius: float = 1.15
@export var ground_ring_height: float = 0.04
@export var ground_ring_energy: float = 1.5

@export_group("Light")
@export var light_energy: float = 2.6
@export var light_range: float = 4.5
@export var ready_light_spike: float = 5.0

const SHEATH_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;
uniform mat4 to_weapon;
uniform float y0 = 0.0;
uniform float y1 = 1.0;
uniform float grip = 0.0;
uniform float wscale = 1.0;
uniform float grow = 0.01;
uniform float charge = 0.0;
uniform float ready = 0.0;
uniform float flash = 0.0;
uniform float fade = 1.0;
uniform float energy = 2.4;
uniform vec3 tint : source_color = vec3(0.3, 0.8, 1.0);
uniform vec3 hot : source_color = vec3(1.0);
varying float h;
varying vec3 lp;
float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}
float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1.0, 0.0, 0.0)), f.x), mix(hash(i + vec3(0.0, 1.0, 0.0)), hash(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(mix(hash(i + vec3(0.0, 0.0, 1.0)), hash(i + vec3(1.0, 0.0, 1.0)), f.x), mix(hash(i + vec3(0.0, 1.0, 1.0)), hash(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}
void vertex() {
	vec3 w = (to_weapon * vec4(VERTEX, 1.0)).xyz;
	h = clamp((w.y - y0) / max(y1 - y0, 0.0001), 0.0, 1.0);
	lp = w * wscale;
	VERTEX += NORMAL * grow * (0.35 + 0.65 * charge + 0.6 * flash);
}
void fragment() {
	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.2);
	float above = smoothstep(grip, grip + 0.07, h); // the energy starts just past the hand
	float front = mix(grip, 1.1, charge);
	float filled = (1.0 - smoothstep(front - 0.07, front, h)) * above;
	float edge = exp(-pow((h - front) / 0.03, 2.0)) * step(0.001, charge) * (1.0 - ready);
	// energy running up the weapon: two layers of stretched noise at different speeds
	float n1 = vnoise(vec3(lp.x * 26.0, lp.y * 7.0 - TIME * 5.5, lp.z * 26.0));
	float n2 = vnoise(vec3(lp.x * 60.0, lp.y * 20.0 - TIME * 12.0, lp.z * 60.0));
	float flow = smoothstep(0.52, 0.9, n1 * 0.62 + n2 * 0.38);
	float beat = 0.5 + 0.5 * sin(TIME * 20.0 - h * 10.0);
	float body = filled * (0.10 + 0.75 * fres + 0.85 * flow);
	float lit = body + (edge * 1.7 + ready * (0.22 + 0.5 * beat * fres + 0.25 * flow) + flash * (0.45 + 0.7 * fres)) * above;
	vec3 col = mix(tint, hot, clamp(edge + flow * filled * 0.45 + ready * 0.4 + flash, 0.0, 1.0));
	ALBEDO = col * lit * energy;
	ALPHA = clamp(lit, 0.0, 1.0) * fade;
}
"""

const RIBBON_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
void fragment() {
	float x = abs(UV.x * 2.0 - 1.0);
	float core = 1.0 - smoothstep(0.0, 0.35, x);
	float soft = pow(1.0 - x, 2.0);
	ALBEDO = COLOR.rgb * (soft + core * 1.6);
	ALPHA = clamp(soft + core, 0.0, 1.0) * COLOR.a;
}
"""

const GLINT_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec3 tint : source_color = vec3(0.3, 0.8, 1.0);
uniform float fade = 1.0;
uniform float spin = 0.0;
void vertex() {
	vec3 s = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s.x, INV_VIEW_MATRIX[1] * s.y, INV_VIEW_MATRIX[2] * s.z, MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float cs = cos(spin);
	float sn = sin(spin);
	p = vec2(p.x * cs - p.y * sn, p.x * sn + p.y * cs);
	float d = length(p);
	float core = exp(-d * d * 26.0);
	float halo = exp(-d * d * 5.0) * 0.22;
	float sx = exp(-abs(p.y) * 46.0) * exp(-abs(p.x) * 2.4);
	float sy = exp(-abs(p.x) * 46.0) * exp(-abs(p.y) * 3.6);
	vec2 q = vec2(p.x + p.y, p.x - p.y) * 0.7071;
	float dg = (exp(-abs(q.y) * 58.0) * exp(-abs(q.x) * 6.0) + exp(-abs(q.x) * 58.0) * exp(-abs(q.y) * 6.0)) * 0.4;
	float v = (core * 1.5 + halo + sx + sy + dg) * (1.0 - smoothstep(0.75, 1.0, d));
	ALBEDO = mix(tint, vec3(1.0), clamp(core * 1.4 + (sx + sy) * 0.6, 0.0, 1.0)) * v * 3.0;
	ALPHA = clamp(v, 0.0, 1.0) * fade;
}
"""

const RING_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform float charge = 0.0;
uniform float ready = 0.0;
uniform float flash = 0.0;
uniform float fade = 1.0;
uniform float energy = 1.5;
uniform vec3 tint : source_color = vec3(0.3, 0.8, 1.0);
uniform vec3 hot : source_color = vec3(1.0);
float band(float x, float c, float w) {
	float d = (x - c) / w;
	return exp(-d * d);
}
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float ang = fract(atan(p.x, -p.y) / 6.2831853 + 1.0);
	float track = band(r, 0.62, 0.006) * 0.16;
	float fillm = 1.0 - smoothstep(charge - 0.004, charge + 0.004, ang);
	fillm = max(fillm, ready);
	float fill = band(r, 0.62, 0.011) * fillm;
	float head = band(r, 0.62, 0.03) * band(ang, charge, 0.012) * (1.0 - ready) * step(0.01, charge) * 1.4;
	// inner tick ring: 36 ticks, the ones the charge has passed light up
	float tk = fract(ang * 36.0);
	float tick = band(r, 0.535, 0.016) * smoothstep(0.30, 0.36, tk) * (1.0 - smoothstep(0.64, 0.70, tk));
	tick *= mix(0.07, 0.55, max(fillm, 0.0));
	// energy drawn inward: thin ripples closing on the player
	float rp = fract(r * 2.6 + TIME * 1.9);
	float rip = smoothstep(0.0, 0.05, rp) * (1.0 - smoothstep(0.05, 0.24, rp));
	rip *= smoothstep(0.12, 0.3, r) * (1.0 - smoothstep(0.38, 0.56, r)) * 0.16 * (0.3 + 0.7 * charge) * (1.0 - ready * 0.6);
	// ready: outward shock ripple, then a slow pulse on the full ring
	float sr = mix(0.2, 0.98, 1.0 - flash);
	float shock = band(r, sr, 0.03) * flash * 1.8;
	float pulse = ready * (0.6 + 0.4 * sin(TIME * 9.0));
	float outer = band(r, 0.70, 0.004) * ready * 0.6;
	float v = track + fill * (0.8 + 0.5 * pulse) + head + tick + rip + shock + outer;
	v *= 1.0 - smoothstep(0.96, 1.0, r);
	vec3 col = mix(tint, hot, clamp(head + shock * 0.6 + ready * 0.3 * fill, 0.0, 1.0));
	ALBEDO = col * v * energy;
	ALPHA = clamp(v, 0.0, 1.0) * fade;
}
"""

var _player: Node3D
var _held: float = 0.0
var _ready_time: float = 0.45
var _tint: Color = Color(0.3, 0.8, 1.0)
var _tier: int = 0
var _driven: int = -1

var _k: float = 0.0
var _fade: float = 0.0
var _flash: float = 0.0
var _is_ready: bool = false
var _was_ready: bool = false
var _ready_age: float = 0.0
var _clock: float = 0.0
var _body: float = 0.0

var _holder: Node3D # player.equipped_weapon_visual
var _model: Node3D # the weapon model inside it
var _y0: float = 0.0
var _y1: float = 1.0
var _cx: float = 0.0
var _cz: float = 0.0
var _rad: float = 0.03
var _grip: float = 0.0
var _sheath_shader: Shader
var _sheaths: Array = [] # [MeshInstance3D, ShaderMaterial, previous overlay]

var _ribbon_mi: MeshInstance3D
var _ribbon_im: ImmediateMesh
var _glint: MeshInstance3D
var _glint_mat: ShaderMaterial
var _ring: MeshInstance3D
var _ring_mat: ShaderMaterial
var _light: OmniLight3D
var _motes: Array = []
var _mote_acc: float = 0.0
var _embers: Array = []
var _ember_acc: float = 0.0
var _arcs: Array = []
var _arc_t: float = 0.0

var _skel: Skeleton3D
var _skel_owner: Node
var _bones: Dictionary = {}
var _saved_pose: Dictionary = {}
var _saved_model: Variant = null
var _pre: Node

## Runs before the AnimationPlayer every frame and takes last frame's wind-up back out, so the pose never piles up.
class PreHook extends Node:
	var fx: Node
	func _init() -> void:
		process_priority = -100
	func _process(_d: float) -> void:
		if fx != null:
			fx.call("_restore_pose")

func _init() -> void:
	process_priority = 960 # after the AnimationPlayer, the player script and weapon_hold_poses.gd (950)

func _ready() -> void:
	_pre = PreHook.new()
	_pre.name = "PoseRestore"
	_pre.set("fx", self)
	add_child(_pre)

## Call every frame while the attack button is held. held = seconds held, ready_time = seconds until the charge is full.
func drive(player: Node3D, held: float, ready_time: float, color: Color, tier: int = 0) -> void:
	_player = player
	_held = held
	_ready_time = maxf(ready_time, 0.05)
	_tint = Color(color.r, color.g, color.b, 1.0)
	_tier = tier
	_driven = Engine.get_process_frames()

func stop() -> void:
	_driven = -1

func is_charged() -> bool:
	return _is_ready

func _process(delta: float) -> void:
	var on := _driven == Engine.get_process_frames() and _player != null and is_instance_valid(_player) and _held >= start_delay
	if on and not _bind_weapon():
		on = false
	if on:
		_k = clampf((_held - start_delay) / maxf(_ready_time - start_delay, 0.02), 0.0, 1.0)
		if _k >= 1.0 and not _is_ready:
			_is_ready = true
			_flash = 1.0
			_ready_age = 0.0
		_was_ready = _is_ready
		_fade = move_toward(_fade, 1.0, delta / maxf(fade_in_time, 0.01))
	else:
		_is_ready = false
		_fade = move_toward(_fade, 0.0, delta / maxf(release_glow_time if _was_ready else fade_out_time, 0.01))
	if on:
		_body = lerpf(_body, _ease_out(_k), clampf(delta * 16.0, 0.0, 1.0))
	else:
		_body = move_toward(_body, 0.0, delta / maxf(body_release_time, 0.01))
	if _fade <= 0.0 and _body <= 0.001:
		_teardown()
		return
	_clock += delta
	_flash = move_toward(_flash, 0.0, delta / maxf(ready_flash_time, 0.01))
	if _is_ready:
		_ready_age += delta
	if _body > 0.001 and body_windup_enabled:
		_apply_body()
	if _model == null or not is_instance_valid(_model) or not _model.is_inside_tree():
		_fade = 0.0
		_teardown()
		return
	_ensure_nodes()
	var hot := _tint.lerp(Color.WHITE, hot_whiteness)
	var ready_f := 1.0 if _is_ready or (not on and _was_ready) else 0.0
	_step_sheath(hot, ready_f)
	_step_ribbons(delta, on, hot)
	_step_glint(ready_f)
	_step_ring(hot, ready_f)
	_step_light(hot)

func _ease_out(x: float) -> float:
	return 1.0 - pow(1.0 - clampf(x, 0.0, 1.0), 2.2)

# ---------------------------------------------------------------- weapon binding

func _bind_weapon() -> bool:
	var h := _player.get("equipped_weapon_visual") as Node3D
	if h == null or not is_instance_valid(h) or not h.is_inside_tree():
		return false
	if h == _holder and _model != null and is_instance_valid(_model):
		return true
	_release_sheath()
	_holder = h
	_model = null
	for c in h.get_children():
		if c is Node3D:
			_model = c as Node3D
			break
	if _model == null:
		return false
	var inv := _model.global_transform.affine_inverse()
	var box := AABB()
	var first := true
	var found: Array = []
	var stack: Array = [_model]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null and (n as MeshInstance3D).visible:
			var mi := n as MeshInstance3D
			var bb := (inv * mi.global_transform) * mi.get_aabb()
			box = bb if first else box.merge(bb)
			first = false
			found.append(mi)
		stack.append_array(n.get_children())
	if found.is_empty():
		_model = null
		return false
	_y0 = box.position.y
	_y1 = box.end.y
	_grip = clampf((0.06 / maxf(_world_scale(), 0.001) - _y0) / maxf(_y1 - _y0, 0.0001), 0.0, 0.45) # the hand holds the model's origin
	_cx = box.get_center().x
	_cz = box.get_center().z
	var s := _world_scale()
	_rad = clampf(minf(box.size.x, box.size.z) * 0.5 * s, 0.02, 0.12)
	if _sheath_shader == null:
		_sheath_shader = Shader.new()
		_sheath_shader.code = SHEATH_SHADER
	for mi: MeshInstance3D in found:
		var m := ShaderMaterial.new()
		m.shader = _sheath_shader
		m.set_shader_parameter("to_weapon", inv * mi.global_transform)
		m.set_shader_parameter("y0", _y0)
		m.set_shader_parameter("y1", _y1)
		m.set_shader_parameter("grip", _grip)
		m.set_shader_parameter("wscale", s)
		m.set_shader_parameter("grow", sheath_thickness / maxf(mi.global_transform.basis.get_scale().x, 0.001))
		_sheaths.append([mi, m, mi.material_overlay])
		mi.material_overlay = m
	return true

func _world_scale() -> float:
	return maxf(_model.global_transform.basis.get_scale().y, 0.001) if _model != null else 1.0

func _release_sheath() -> void:
	for e in _sheaths:
		var mi: Variant = e[0]
		if is_instance_valid(mi) and (mi as MeshInstance3D).material_overlay == e[1]:
			(mi as MeshInstance3D).material_overlay = e[2]
	_sheaths.clear()

## World point on the weapon's long axis, t = 0 at the grip end of the model and 1 at the far tip.
func _axis(t: float) -> Vector3:
	return _model.global_transform * Vector3(_cx, lerpf(_y0, _y1, t), _cz)

func _axis_dir() -> Vector3:
	var d := _axis(1.0) - _axis(0.0)
	return d.normalized() if d.length_squared() > 0.000001 else Vector3.UP

func _perp(dir: Vector3) -> Vector3:
	var a := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
	a -= dir * a.dot(dir)
	if a.length_squared() < 0.0001:
		a = dir.cross(Vector3.RIGHT)
	return a.normalized()

func _teardown() -> void:
	_release_sheath()
	_holder = null
	_model = null
	_k = 0.0
	_flash = 0.0
	_was_ready = false
	_body = 0.0
	_motes.clear()
	_embers.clear()
	_arcs.clear()
	for n in [_ribbon_mi, _glint, _ring, _light]:
		if n != null and is_instance_valid(n):
			(n as Node3D).visible = false
	if _ribbon_im != null:
		_ribbon_im.clear_surfaces()

func _exit_tree() -> void:
	_restore_pose()
	_release_sheath()

func _ensure_nodes() -> void:
	if _ribbon_mi == null:
		_ribbon_im = ImmediateMesh.new()
		_ribbon_mi = MeshInstance3D.new()
		_ribbon_mi.name = "ChargeRibbons"
		_ribbon_mi.mesh = _ribbon_im
		_ribbon_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ribbon_mi.extra_cull_margin = 8.0
		var sh := Shader.new()
		sh.code = RIBBON_SHADER
		var m := ShaderMaterial.new()
		m.shader = sh
		_ribbon_mi.material_override = m
		add_child(_ribbon_mi)
		_glint = _quad("ChargeGlint", GLINT_SHADER)
		_glint_mat = _glint.material_override as ShaderMaterial
		_ring = _quad("ChargeFloorRing", RING_SHADER)
		_ring.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
		_ring_mat = _ring.material_override as ShaderMaterial
		_light = OmniLight3D.new()
		_light.name = "ChargeLight"
		_light.shadow_enabled = false
		_light.omni_attenuation = 1.4
		add_child(_light)
	_ribbon_mi.visible = true
	_light.visible = true

func _quad(node_name: String, code: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	mi.mesh = q
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 4.0
	var sh := Shader.new()
	sh.code = code
	var m := ShaderMaterial.new()
	m.shader = sh
	mi.material_override = m
	mi.visible = false
	add_child(mi)
	return mi

# ---------------------------------------------------------------- blade sheath

func _step_sheath(hot: Color, ready_f: float) -> void:
	for e in _sheaths:
		var m := e[1] as ShaderMaterial
		m.set_shader_parameter("charge", _k)
		m.set_shader_parameter("ready", ready_f)
		m.set_shader_parameter("flash", _flash)
		m.set_shader_parameter("fade", _fade)
		m.set_shader_parameter("energy", sheath_energy * brightness)
		m.set_shader_parameter("tint", _tint)
		m.set_shader_parameter("hot", hot)

# ---------------------------------------------------------------- gather streaks, arcs, embers (one ribbon mesh)

func _step_ribbons(delta: float, on: bool, hot: Color) -> void:
	var cam := get_viewport().get_camera_3d()
	_ribbon_im.clear_surfaces()
	if cam == null:
		return
	var eye := cam.global_position
	var dir := _axis_dir()
	# spawn
	if on and gather_enabled and not _is_ready:
		_mote_acc += gather_per_second * (0.35 + 0.65 * _k) * delta
		while _mote_acc >= 1.0:
			_mote_acc -= 1.0
			var off := Vector3(randf_range(-1.0, 1.0), randf_range(-0.35, 1.0), randf_range(-1.0, 1.0)).normalized()
			_motes.append({"h": randf_range(0.2, 0.95), "off": off * gather_radius * randf_range(0.6, 1.0), "age": 0.0,
				"life": gather_time * randf_range(0.8, 1.25), "sw": deg_to_rad(gather_swirl_degrees) * randf_range(0.5, 1.0) * (1.0 if randf() < 0.75 else -1.0)})
	if on and _is_ready:
		_ember_acc += embers_per_second * delta
		while _ember_acc >= 1.0:
			_ember_acc -= 1.0
			var at := _axis(randf_range(0.25, 1.0)) + _perp(dir) * _rad * 1.2
			_embers.append({"p": at, "v": Vector3(randf_range(-0.25, 0.25), ember_rise_speed * randf_range(0.6, 1.2), randf_range(-0.25, 0.25)), "age": 0.0, "life": randf_range(0.35, 0.7)})
	_arc_t -= delta
	if _arc_t <= 0.0:
		_arc_t = arc_interval * randf_range(0.7, 1.4)
		_arcs.clear()
		if arcs_enabled and on:
			_make_arcs(dir)
	var verts: Array = []
	# gather streaks: each mote closes on its point of the weapon, speeding up, swirling round the weapon's axis
	var i := _motes.size() - 1
	while i >= 0:
		var m: Dictionary = _motes[i]
		m["age"] = float(m["age"]) + delta
		var t := float(m["age"]) / float(m["life"])
		if t >= 1.0:
			_motes.remove_at(i)
		else:
			var target := _axis(float(m["h"]))
			var t0 := maxf(t - 0.2, 0.0)
			var head := target + (m["off"] as Vector3).rotated(dir, float(m["sw"]) * t) * pow(1.0 - t, 1.8)
			var tail := target + (m["off"] as Vector3).rotated(dir, float(m["sw"]) * t0) * pow(1.0 - t0, 1.8)
			var a := smoothstep(0.0, 0.25, t) * _fade
			var c := _tint.lerp(hot, t * t)
			_streak(verts, tail, head, gather_width * (0.5 + 0.5 * t), eye, Color(c.r, c.g, c.b, 0.0), Color(c.r, c.g, c.b, a))
		i -= 1
	i = _embers.size() - 1
	while i >= 0:
		var e: Dictionary = _embers[i]
		e["age"] = float(e["age"]) + delta
		var t := float(e["age"]) / float(e["life"])
		if t >= 1.0:
			_embers.remove_at(i)
		else:
			e["p"] = (e["p"] as Vector3) + (e["v"] as Vector3) * delta
			var a := (1.0 - t) * _fade
			var c := hot.lerp(_tint, t)
			_streak(verts, (e["p"] as Vector3) - (e["v"] as Vector3) * 0.07, e["p"], gather_width * 0.8 * (1.0 - t * 0.6), eye, Color(c.r, c.g, c.b, 0.0), Color(c.r, c.g, c.b, a))
		i -= 1
	for arc: Dictionary in _arcs:
		_ribbon(verts, arc["pts"], float(arc["w"]), eye, Color(hot.r, hot.g, hot.b, float(arc["a"]) * _fade))
	if verts.is_empty():
		return
	_ribbon_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for v: Array in verts:
		var vc: Color = v[2]
		_ribbon_im.surface_set_color(Color(vc.r, vc.g, vc.b, vc.a * brightness))
		_ribbon_im.surface_set_uv(v[1])
		_ribbon_im.surface_add_vertex(v[0])
	_ribbon_im.surface_end()

func _make_arcs(dir: Vector3) -> void:
	var s := _axis(1.0).distance_to(_axis(0.0))
	var n := 0
	if _is_ready:
		n = 2 + (1 if randf() < 0.5 else 0)
	elif _k > 0.3 and randf() < _k:
		n = 1
	for j in n:
		var top := 1.0 if _is_ready else maxf(_k, 0.2)
		var a := randf_range(0.12, maxf(top - 0.2, 0.13))
		var b := minf(a + randf_range(0.2, 0.5), top)
		var pts: PackedVector3Array = []
		var side := _perp(dir)
		var steps := 7
		for q in steps + 1:
			var f := float(q) / float(steps)
			var p := _axis(lerpf(a, b, f)) + side.rotated(dir, f * randf_range(1.5, 3.5)) * (_rad * 1.3 + 0.012)
			p += _perp(dir) * randf_range(0.0, 0.028) + dir * randf_range(-0.02, 0.02) * s
			pts.append(p)
		_arcs.append({"pts": pts, "w": arc_width, "a": randf_range(0.6, 1.0)})
	if _is_ready and (randf() < 0.55 or _flash > 0.4): # one that leaps off the weapon into the air
		var from := _axis(randf_range(0.3, 1.0))
		var out := (_perp(dir) + dir * randf_range(-0.2, 0.6)).normalized()
		var reach := arc_leap * randf_range(0.5, 1.0) * (1.0 + _flash)
		var pts: PackedVector3Array = []
		var steps := 6
		for q in steps + 1:
			var f := float(q) / float(steps)
			var p := from + out * reach * f
			if q > 0:
				p += Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * 0.035 * (0.5 + f)
			pts.append(p)
		_arcs.append({"pts": pts, "w": arc_width * 0.8, "a": randf_range(0.5, 0.9)})

## Camera-facing tapered quad from a (thin, colour ca) to b (full width, colour cb).
func _streak(verts: Array, a: Vector3, b: Vector3, width: float, eye: Vector3, ca: Color, cb: Color) -> void:
	var d := b - a
	if d.length_squared() < 0.0000001:
		return
	var side := d.cross(eye - b)
	if side.length_squared() < 0.0000001:
		return
	side = side.normalized() * width * 0.5
	var a0 := a - side * 0.15
	var a1 := a + side * 0.15
	var b0 := b - side
	var b1 := b + side
	verts.append([a0, Vector2(0.0, 0.0), ca])
	verts.append([a1, Vector2(1.0, 0.0), ca])
	verts.append([b0, Vector2(0.0, 1.0), cb])
	verts.append([a1, Vector2(1.0, 0.0), ca])
	verts.append([b1, Vector2(1.0, 1.0), cb])
	verts.append([b0, Vector2(0.0, 1.0), cb])

## Camera-facing ribbon through pts, pinched at both ends.
func _ribbon(verts: Array, pts: PackedVector3Array, width: float, eye: Vector3, col: Color) -> void:
	var n := pts.size()
	if n < 2:
		return
	var l: Array = []
	var r: Array = []
	for q in n:
		var d := pts[mini(q + 1, n - 1)] - pts[maxi(q - 1, 0)]
		var side := d.cross(eye - pts[q])
		side = side.normalized() if side.length_squared() > 0.0000001 else Vector3.ZERO
		var w := width * 0.5 * sin(PI * clampf((float(q) + 0.35) / (float(n - 1) + 0.7), 0.0, 1.0))
		l.append(pts[q] - side * w)
		r.append(pts[q] + side * w)
	for q in n - 1:
		var v0 := float(q) / float(n - 1)
		var v1 := float(q + 1) / float(n - 1)
		verts.append([l[q], Vector2(0.0, v0), col])
		verts.append([r[q], Vector2(1.0, v0), col])
		verts.append([l[q + 1], Vector2(0.0, v1), col])
		verts.append([r[q], Vector2(1.0, v0), col])
		verts.append([r[q + 1], Vector2(1.0, v1), col])
		verts.append([l[q + 1], Vector2(0.0, v1), col])

# ---------------------------------------------------------------- glint, floor ring, light

func _step_glint(ready_f: float) -> void:
	var vis := _is_ready and ready_f > 0.0 and _fade > 0.0 # gone the moment the swing starts
	_glint.visible = vis
	if not vis:
		return
	var pop := sin(PI * clampf(1.0 - _flash, 0.0, 1.0)) if _flash > 0.0 else 0.0 # 0 -> 1 -> 0 across the flash
	var idle := glint_idle_size * (0.85 + 0.15 * sin(_clock * 13.0))
	var size := maxf(glint_size * pop, idle)
	_glint.global_position = _axis(1.0)
	_glint.scale = Vector3.ONE * size
	_glint_mat.set_shader_parameter("tint", _tint)
	_glint_mat.set_shader_parameter("fade", _fade * brightness)
	_glint_mat.set_shader_parameter("spin", _ready_age * 0.9)

func _step_ring(hot: Color, ready_f: float) -> void:
	var vis := ground_ring_enabled and _fade > 0.0 and _player != null and is_instance_valid(_player)
	_ring.visible = vis
	if not vis:
		return
	_ring.global_position = _player.global_position + Vector3(0.0, ground_ring_height, 0.0)
	_ring.scale = Vector3.ONE * (ground_ring_radius * 2.0 / 0.62) # the charge ring sits at 62% of the quad's half size
	_ring_mat.set_shader_parameter("charge", _k)
	_ring_mat.set_shader_parameter("ready", ready_f)
	_ring_mat.set_shader_parameter("flash", _flash)
	_ring_mat.set_shader_parameter("fade", _fade)
	_ring_mat.set_shader_parameter("energy", ground_ring_energy * brightness)
	_ring_mat.set_shader_parameter("tint", _tint)
	_ring_mat.set_shader_parameter("hot", hot)

func _step_light(hot: Color) -> void:
	_light.global_position = _axis(0.6)
	_light.omni_range = light_range
	_light.light_color = _tint.lerp(hot, 0.35 + 0.5 * _flash)
	var flick := 0.88 + 0.12 * sin(_clock * 31.0) * sin(_clock * 17.3)
	_light.light_energy = (light_energy * _ease_out(_k) * flick + ready_light_spike * _flash) * _fade * brightness

# ---------------------------------------------------------------- body wind-up (layered after the hold stance)

func _find_skeleton() -> bool:
	if _skel != null and is_instance_valid(_skel) and _skel_owner == _player:
		return true
	_skel = null
	_bones.clear()
	var visual := _player.get_node_or_null("Visual")
	if visual == null:
		return false
	_skel = visual.find_child("Skeleton3D", true, false) as Skeleton3D
	if _skel == null:
		return false
	_skel_owner = _player
	for i in _skel.get_bone_count():
		var n := _skel.get_bone_name(i)
		var k := n.find("_")
		var short := (n.substr(k + 1) if k >= 0 else n).replace("mixamorig:", "")
		if short in ["Spine", "Spine1", "Spine2", "Neck", "RightArm", "RightForeArm", "RightHand"]:
			_bones[short] = i
	return _bones.has("Spine") and _bones.has("Spine2")

func _windup_pose() -> Dictionary:
	var holds: Variant = _player.get("_archetype_holds")
	var style := "one_hand_blade"
	if holds is Node and is_instance_valid(holds):
		var wid := str((holds as Node).get("weapon_id"))
		if windup_weapon_overrides.has(wid):
			return windup_weapon_overrides[wid]
		style = str((holds as Node).get("style"))
	return windup_poses.get(style, {"twist": 24.0, "lean": 4.0})

func _apply_body() -> void:
	if _player == null or not is_instance_valid(_player) or not _find_skeleton():
		return
	var pose := _windup_pose()
	var w := clampf(_body * body_windup_strength, 0.0, 1.5)
	var shake := 0.0
	if _is_ready:
		shake = deg_to_rad(strain_tremble_degrees) * sin(_clock * TAU * strain_tremble_hz) * (0.6 + 0.4 * sin(_clock * TAU * strain_tremble_hz * 0.37))
	# remember the pose we are about to bend, so PreHook can put it back before the next animation step
	_saved_pose.clear()
	for key: String in _bones:
		_saved_pose[_bones[key]] = _skel.get_bone_pose_rotation(_bones[key])
	# skeleton space: up +Y, the model faces +Z, its weapon (right) side is -X
	var twist := deg_to_rad(float(pose.get("twist", 0.0))) * w
	var lean := deg_to_rad(float(pose.get("lean", 0.0))) * w
	var third := Quaternion(Vector3.UP, -twist / 3.0)
	for key in ["Spine", "Spine1", "Spine2"]:
		if _bones.has(key):
			_turn_bone(_bones[key], third)
	if _bones.has("Spine1"):
		_turn_bone(_bones["Spine1"], Quaternion(Vector3.RIGHT, lean))
	if _bones.has("Neck"): # keep the eyes on the target
		_turn_bone(_bones["Neck"], Quaternion(Vector3.UP, twist * 0.85) * Quaternion(Vector3.RIGHT, -lean * 0.6))
	var wc := minf(w, 1.0)
	if pose.has("upper") and _bones.has("RightArm") and _bones.has("RightForeArm"):
		_aim_bone(_bones["RightArm"], _bones["RightForeArm"], pose["upper"], wc)
		if shake != 0.0:
			_turn_bone(_bones["RightArm"], Quaternion(Vector3.RIGHT, shake))
	if pose.has("fore") and _bones.has("RightForeArm") and _bones.has("RightHand"):
		_aim_bone(_bones["RightForeArm"], _bones["RightHand"], pose["fore"], wc)
	# the weapon itself swings to its wind-up direction about the hand
	if pose.has("weapon") and _model != null and is_instance_valid(_model) and _holder != null and is_instance_valid(_holder):
		var f: Vector3 = _player.call("get_facing_direction") if _player.has_method("get_facing_direction") else Vector3.FORWARD
		var right := f.cross(Vector3.UP).normalized()
		var v: Vector3 = pose["weapon"]
		var want := (right * v.x + Vector3.UP * v.y + f * v.z).normalized()
		var cur := _model.global_transform.basis.y.normalized()
		if cur.dot(want) < 0.9999:
			var axis := cur.cross(want)
			axis = axis.normalized() if axis.length_squared() > 0.000001 else right
			var rot := Basis(axis, cur.angle_to(want) * wc)
			if shake != 0.0:
				rot = Basis(right, shake * 2.0) * rot
			_saved_model = _model.transform
			var pivot := _holder.global_position
			_model.global_transform = Transform3D(rot, pivot - rot * pivot) * _model.global_transform

## Swings bone b (about its own joint) so it points at dir, given in the character's space (x = weapon side, y up, z forward).
func _aim_bone(b: int, child: int, dir: Vector3, weight: float) -> void:
	var from := _skel.get_bone_global_pose(child).origin - _skel.get_bone_global_pose(b).origin
	var want := Vector3(-dir.x, dir.y, dir.z)
	if from.length_squared() < 0.0000001 or want.length_squared() < 0.0000001:
		return
	from = from.normalized()
	want = want.normalized()
	var axis := from.cross(want)
	if axis.length_squared() < 0.000001:
		return
	_turn_bone(b, Quaternion(axis.normalized(), from.angle_to(want) * weight))

## Turns a bone by q given in skeleton space (about the bone's own joint); its children follow.
func _turn_bone(b: int, q: Quaternion) -> void:
	var g := _skel.get_bone_global_pose(b).basis.orthonormalized()
	var p := _skel.get_bone_parent(b)
	var pg := _skel.get_bone_global_pose(p).basis.orthonormalized() if p >= 0 else Basis.IDENTITY
	_skel.set_bone_pose_rotation(b, (pg.inverse() * (Basis(q) * g)).get_rotation_quaternion())

func _restore_pose() -> void:
	if not _saved_pose.is_empty():
		if _skel != null and is_instance_valid(_skel):
			for b: int in _saved_pose:
				_skel.set_bone_pose_rotation(b, _saved_pose[b])
		_saved_pose.clear()
	if _saved_model != null:
		if _model != null and is_instance_valid(_model):
			_model.transform = _saved_model
		_saved_model = null
