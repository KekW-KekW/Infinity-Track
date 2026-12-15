extends Node
## HP Stim-Pack use animation with a gradual heal. STANDALONE PREVIEW PIECE: nothing in the game loads this script yet
## (stim_packs.gd / stim_pack_hud.gd are untouched and still heal instantly). See scenes/tools/item_animation_preview.tscn.
##
## What it does when use() is called:
##   1. Space Nomad's free (left) hand draws the injector, lifts it beside the helmet and plugs it into the suit's med
##      port (the round module on the side of the helmet, where it can be seen from the front and from the game camera
##      behind). The motion is the baked clip in stim_anim_clip_path, played as an UPPER-BODY LAYER through a
##      SkeletonModifier3D: only the injecting arm, the chest, the neck and the head are overridden, so walking,
##      sprinting and the blade arm keep whatever the player's AnimationPlayer is doing, and no collision shape or
##      hitbox is touched. A two-bone reach steers the hand so the needle really ends on the port.
##   2. At stim_inject_point the dose empties (the vial drains), the port flashes and vents.
##   3. stim_heal_delay_after_anim seconds after the animation ends, the heal starts and arrives GRADUALLY over
##      stim_heal_duration seconds (0.5 s), never in one jump. Each frame's share is handed to heal_sink and heal_tick.
##
## Wiring it later (not done): add this node under the player, call setup(player.visual), set
##   heal_sink = PlayerHealth.heal   and   stim_heal_amount = StimPacks.stim_heal_amount
## then call use() where stim_pack_hud.gd calls StimPacks.try_use() today.
## Every lookup is null-safe: with no skeleton or no clip the arm motion is skipped and the effects and the heal still run.

const StimPackModel := preload("res://scripts/stim_pack_model.gd")

signal use_started
## The needle went in (stim_inject_point of the animation).
signal injected
signal heal_started(total: float)
## `amount` HP arrived this frame; `healed` of `total` so far.
signal heal_tick(amount: float, healed: float, total: float)
signal heal_finished(total: float)
signal use_finished

@export_group("HP Stim-Pack Use Animation")
@export var stim_anim_enabled: bool = true
## Baked injection clip (built by scripts/tools/build_item_animations.gd from the Universal Animation Library "Consume").
@export_file("*.res", "*.tres") var stim_anim_clip_path: String = "res://animations/item_anims/consume.res"
## Seconds the draw / inject / lower motion takes (the clip is time-scaled to fit).
@export_range(0.3, 3.0, 0.05) var stim_anim_duration: float = 1.0
## Point of the animation (0..1) where the needle goes in.
@export_range(0.1, 0.9, 0.01) var stim_inject_point: float = 0.46
@export_range(0.0, 0.5, 0.01) var stim_anim_blend_in: float = 0.1
@export_range(0.0, 0.5, 0.01) var stim_anim_blend_out: float = 0.2
## true: only the injecting arm, chest, neck and head follow the clip (legs and the blade arm keep moving normally).
## false: the whole body plays the clip.
@export var stim_anim_upper_body_only: bool = true
## "Left" keeps the blade hand free. "Right" needs the mirrored clip (consume_left.res).
@export_enum("Left", "Right") var stim_injecting_hand: String = "Left"
## 0..1: how firmly the hand is steered to the med port around the injection (0 = the clip's own hand-to-mouth path).
@export_range(0.0, 1.0, 0.05) var stim_hand_aim_strength: float = 1.0
## Where the hand waits, seen from the med port (x = out to the injecting side, y = up, z = forward).
@export var stim_hand_wait_direction: Vector3 = Vector3(1.0, 0.1, 0.3)
## Degrees the head tips away from the needle when it goes in.
@export_range(0.0, 25.0, 0.5) var stim_head_flinch_degrees: float = 9.0

@export_group("Gradual Heal")
## HP restored by one injection (the game's value is StimPacks.stim_heal_amount).
@export var stim_heal_amount: float = 35.0
## Seconds between the end of the animation and the first HP arriving.
@export_range(0.0, 1.0, 0.01) var stim_heal_delay_after_anim: float = 0.12
## Seconds the HP takes to arrive. 0 = instant.
@export_range(0.0, 3.0, 0.05) var stim_heal_duration: float = 0.5
## 0 = HP arrives at a steady rate; 1 = fast at first, easing off at the end.
@export_range(0.0, 1.0, 0.05) var stim_heal_ease_out: float = 0.0

@export_group("Injector In Hand")
@export var stim_show_injector: bool = true
## Injector length as a share of Space Nomad's height.
@export_range(0.05, 0.4, 0.005) var stim_injector_length_ratio: float = 0.15
## How far the needle goes in, as a share of body height.
@export_range(0.0, 0.05, 0.001) var stim_needle_depth: float = 0.018
## Bone the med port rides on (short Mixamo name).
@export var stim_port_bone: String = "Head"
## Med port position from that bone's joint, as shares of body height, in the bone's own space
## (x = toward the injecting hand, y = up, z = forward). The default is the round module on the side of the helmet.
@export var stim_port_offset: Vector3 = Vector3(0.086, 0.068, 0.0)
## Middle of the palm from the hand joint, as shares of body height, in the hand's own space (y runs toward the fingers).
@export var stim_grip_offset: Vector3 = Vector3(0.0, 0.04, 0.0)
## Twist of the injector around its needle, degrees (turns the gauge / vial face).
@export_range(-180.0, 180.0, 1.0) var stim_injector_twist_degrees: float = 0.0
@export_range(0.0, 3.0, 0.05) var stim_injector_glow: float = 1.4

@export_group("Effects")
@export var stim_effects_enabled: bool = true
@export var stim_glow_color: Color = Color(1.0, 0.1, 0.12)
## Brightness of the green wash that climbs the body while HP arrives.
@export_range(0.0, 4.0, 0.05) var stim_body_glow_strength: float = 0.8
@export_range(0.0, 8.0, 0.1) var stim_light_energy: float = 1.2
## Rising motes around the body during the heal.
@export_range(0, 80, 1) var stim_mote_count: int = 28
## Jets of vented gas at the med port when the dose goes in.
@export_range(0, 40, 1) var stim_vent_puff_count: int = 16

## Optional: called with each frame's HP share (for the game: PlayerHealth.heal). Leave empty to only get the signals.
var heal_sink: Callable = Callable()

const BODY_WASH_SHADER := """shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never;
uniform vec4 tint : source_color = vec4(0.3, 1.0, 0.22, 1.0);
uniform float strength = 0.0;
// 0..1 height of the rising band, in body heights.
uniform float band = 0.0;
uniform float body_height = 1.0;
uniform float feet_y = 0.0;
varying vec3 world_pos;
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float h = clamp((world_pos.y - feet_y) / max(body_height, 0.001), 0.0, 1.2);
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.2);
	// Bright band that climbs from the boots to the helmet, with a soft wake below it.
	float edge = smoothstep(0.05, 0.0, abs(h - band));
	float wake = smoothstep(band - 0.6, band, h) * step(h, band);
	float scan = 0.75 + 0.25 * sin(world_pos.y * 90.0 - TIME * 14.0);
	float a = (rim * (0.12 + wake * 0.5) + edge * 0.7) * scan;
	ALBEDO = tint.rgb * a * strength;
}
"""

const RING_SHADER := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform vec4 tint : source_color = vec4(0.3, 1.0, 0.22, 1.0);
uniform float progress = 0.0;
uniform float strength = 0.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float ring_r = mix(0.18, 0.92, progress);
	float ring = smoothstep(0.07, 0.0, abs(r - ring_r));
	float inner = smoothstep(0.03, 0.0, abs(r - ring_r * 0.62)) * 0.45;
	float ticks = step(0.55, fract(ang / TAU * 24.0 + TIME * 0.35)) * smoothstep(0.05, 0.0, abs(r - ring_r * 0.82)) * 0.6;
	float fill = smoothstep(ring_r, 0.0, r) * 0.1;
	float a = (ring + inner + ticks + fill) * (1.0 - progress * progress) * smoothstep(1.0, 0.9, r);
	ALBEDO = tint.rgb * a * strength;
}
"""

## Plays the clip's upper-body tracks on top of whatever the AnimationPlayer set this frame, and keeps the injector in the hand.
class UpperBodyLayer extends SkeletonModifier3D:
	var clip: Animation
	var clip_time: float = 0.0
	var weight: float = 0.0
	## bone index -> track index / 0..1 share of the layer that bone takes.
	var bone_tracks: Dictionary = {}
	var bone_share: Dictionary = {}
	var head_bone: int = -1
	var neck_bone: int = -1 # the bone the med port rides on
	var hand_bone: int = -1
	var head_tilt: float = 0.0 # radians, signed toward the side away from the needle
	var injector: Node3D
	var injector_scale: float = 1.0
	var neck_offset: Vector3 = Vector3.ZERO # med port from that bone, skeleton units, bone axes
	var grip_offset: Vector3 = Vector3.ZERO # skeleton units, hand axes
	var twist: float = 0.0
	var plunge: float = 0.0 # skeleton units the needle is pushed into the port
	var reach: float = 0.1 # grip-to-needle-tip distance, skeleton units
	var arm_bone: int = -1
	var forearm_bone: int = -1
	var plunge_max: float = 0.0
	## 0..1: how far the upper arm is swung so the hand ends up beside the med port instead of in front of the visor.
	var aim_weight: float = 0.0
	var hand_out: Vector3 = Vector3(1.0, 0.1, 0.3) # direction from the port to where the hand waits, model axes

	func _process_modification_with_delta(_delta: float) -> void:
		var skel := get_skeleton()
		if skel == null:
			return
		if clip != null and weight > 0.0:
			for b: int in bone_tracks:
				var q: Quaternion = clip.rotation_track_interpolate(int(bone_tracks[b]), clip_time)
				var w := clampf(weight * float(bone_share[b]), 0.0, 1.0)
				skel.set_bone_pose_rotation(b, skel.get_bone_pose_rotation(b).slerp(q, w).normalized())
		if aim_weight > 0.001 and arm_bone >= 0 and forearm_bone >= 0 and hand_bone >= 0 and neck_bone >= 0:
			_reach_hand(skel, port_point(skel) + hand_out.normalized() * maxf(reach - plunge, 0.0) - _palm(skel), aim_weight)
		if head_bone >= 0 and absf(head_tilt) > 0.0001:
			var g := skel.get_bone_global_pose(head_bone).basis.orthonormalized()
			var local_axis := (g.inverse() * Vector3(0.0, 0.0, 1.0)).normalized()
			skel.set_bone_pose_rotation(head_bone, (skel.get_bone_pose_rotation(head_bone) * Quaternion(local_axis, head_tilt)).normalized())
		_place_injector(skel)

	## The med port, skeleton space.
	func port_point(skel: Skeleton3D) -> Vector3:
		var g := skel.get_bone_global_pose(neck_bone)
		return g.origin + g.basis.orthonormalized() * neck_offset

	## Offset from the hand joint to the middle of the palm, skeleton space.
	func _palm(skel: Skeleton3D) -> Vector3:
		return skel.get_bone_global_pose(hand_bone).basis.orthonormalized() * grip_offset

	## Two-bone reach: bends the elbow and swings the upper arm so the hand joint lands on `target` (skeleton space),
	## keeping the elbow on the side the clip had it. `weight` blends from the clip's own hand position.
	func _reach_hand(skel: Skeleton3D, target: Vector3, weight: float) -> void:
		var s_pos := skel.get_bone_global_pose(arm_bone).origin
		var e_pos := skel.get_bone_global_pose(forearm_bone).origin
		var h_pos := skel.get_bone_global_pose(hand_bone).origin
		var goal := h_pos.lerp(target, clampf(weight, 0.0, 1.0))
		var l1 := s_pos.distance_to(e_pos)
		var l2 := e_pos.distance_to(h_pos)
		var to_goal := goal - s_pos
		if l1 < 0.0001 or l2 < 0.0001 or to_goal.length() < 0.0001:
			return
		var d := clampf(to_goal.length(), absf(l1 - l2) + 0.001, l1 + l2 - 0.001)
		var dir := to_goal.normalized()
		var pole := (e_pos - s_pos) - dir * (e_pos - s_pos).dot(dir)
		if pole.length() < 0.0001:
			pole = Vector3(hand_out.x, -0.6, -0.3)
			pole -= dir * pole.dot(dir)
		pole = pole.normalized()
		var along := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
		var out := sqrt(maxf(l1 * l1 - along * along, 0.0))
		var elbow := s_pos + dir * along + pole * out
		_swing(skel, arm_bone, e_pos - s_pos, elbow - s_pos)
		var e_now := skel.get_bone_global_pose(forearm_bone).origin
		var h_now := skel.get_bone_global_pose(hand_bone).origin
		_swing(skel, forearm_bone, h_now - e_now, s_pos + dir * d - e_now)

	## Turns `bone` by the shortest arc that takes direction `from` to `to` (skeleton space).
	func _swing(skel: Skeleton3D, bone: int, from: Vector3, to: Vector3) -> void:
		var a := from.normalized()
		var b := to.normalized()
		var dot := a.dot(b)
		if dot > 0.99999 or dot < -0.999:
			return
		var g := skel.get_bone_global_pose(bone).basis.orthonormalized()
		var parent := skel.get_bone_parent(bone)
		var parent_g := skel.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
		skel.set_bone_pose_rotation(bone, (parent_g.inverse() * (Basis(Quaternion(a, b)) * g)).get_rotation_quaternion())

	## The pistol grip sits in the palm and the needle points at the med port.
	func _place_injector(skel: Skeleton3D) -> void:
		if injector == null or not is_instance_valid(injector) or not injector.visible or hand_bone < 0:
			return
		var palm := skel.get_bone_global_pose(hand_bone).origin + _palm(skel)
		var target := palm + Vector3(0.0, 0.3, 0.0)
		if neck_bone >= 0:
			target = port_point(skel)
		var to_neck := target - palm
		var dist := to_neck.length()
		if dist < 0.0001:
			return
		var dir := to_neck / dist
		# Model frame: e1 runs from the grip to the needle tip, e3 is the gauge / cross face (+Z).
		var e1 := (TIP_AT - GRIP_AT).normalized()
		var e3 := Vector3(0.0, 0.0, 1.0)
		var e2 := e3.cross(e1)
		# World frame: the needle on `dir`, the face turned forward and out so the vial shows.
		var face := Vector3(hand_out.x * 0.6, 0.25, 1.0)
		face = (face - dir * face.dot(dir))
		if face.length() < 0.001:
			face = Vector3(0.0, 1.0, 0.0) - dir * dir.y
		var f3 := face.normalized().rotated(dir, twist)
		var f2 := f3.cross(dir)
		var basis := Basis(dir, f2, f3) * Basis(e1, e2, e3).inverse()
		# While the hand is closer than the needle is long, the injector slides back so the tip never passes the port.
		var back := maxf(reach - plunge_max - dist, 0.0)
		var origin := palm - dir * back - basis * (GRIP_AT * injector_scale)
		injector.transform = Transform3D(basis.scaled(Vector3.ONE * injector_scale), origin)

	## Where the palm holds the pistol grip and where the needle ends, in the injector model's own units.
	const GRIP_AT := Vector3(0.188, 0.223, 0.0)
	const TIP_AT := Vector3(0.0, -0.3, 0.0)

var _skel: Skeleton3D
var _model_root: Node3D
var _layer: UpperBodyLayer
var _clip: Animation
var _injector: Node3D
var _liquid: MeshInstance3D
var _liquid_home_y: float = 0.0
var _liquid_half: float = 0.062
var _rig_height: float = 1.0
var _feet_y: float = 0.0
var _side: float = 1.0 # +1 = left hand (model +X), -1 = right

var _busy: bool = false
var _t: float = 0.0
var _did_inject: bool = false
var _heal_total: float = 0.0
var _healed: float = 0.0
var _heal_started: bool = false
var _heal_done: bool = false

var _wash_mat: ShaderMaterial
var _wash_meshes: Array[MeshInstance3D] = []
var _light: OmniLight3D
var _ring: MeshInstance3D
var _ring_mat: ShaderMaterial
var _motes: CPUParticles3D
var _vent: CPUParticles3D
var _dot_tex: GradientTexture2D

## Binds the animation to a character. `model_root` is the node that holds the Skeleton3D (the player's "Visual").
## Safe to call with null or a model without a skeleton: use() then runs the effects and the heal only.
func setup(model_root: Node3D) -> void:
	_teardown()
	_model_root = model_root
	if model_root == null:
		return
	_skel = model_root.find_child("Skeleton3D", true, false) as Skeleton3D
	_clip = null
	if stim_anim_clip_path != "" and ResourceLoader.exists(stim_anim_clip_path):
		_clip = load(stim_anim_clip_path) as Animation
	_side = 1.0 if stim_injecting_hand == "Left" else -1.0
	if _skel == null:
		return
	_measure_rig()
	_layer = UpperBodyLayer.new()
	_layer.name = "StimInjectLayer"
	_skel.add_child(_layer)
	_layer.clip = _clip
	_layer.head_bone = _bone("Head")
	_layer.neck_bone = _bone(stim_port_bone)
	_layer.hand_bone = _bone(stim_injecting_hand + "Hand")
	_layer.arm_bone = _bone(stim_injecting_hand + "Arm")
	_layer.forearm_bone = _bone(stim_injecting_hand + "ForeArm")
	_layer.plunge_max = _rig_height * stim_needle_depth
	_layer.hand_out = Vector3(stim_hand_wait_direction.x * _side, stim_hand_wait_direction.y, stim_hand_wait_direction.z)
	_map_tracks()
	if stim_show_injector:
		_build_injector()

func is_busy() -> bool:
	return _busy

## Seconds from use() to: the needle going in, the animation ending, the first HP, the last HP.
func get_timeline() -> Dictionary:
	var d := maxf(stim_anim_duration, 0.05) if stim_anim_enabled else 0.0
	var heal_start := d + maxf(stim_heal_delay_after_anim, 0.0)
	return {
		"inject": d * stim_inject_point,
		"anim_end": d,
		"heal_start": heal_start,
		"heal_end": heal_start + maxf(stim_heal_duration, 0.0),
	}

## Starts one injection. `heal_amount` < 0 uses stim_heal_amount. Returns false (and does nothing) while one is running.
func use(heal_amount: float = -1.0) -> bool:
	if _busy:
		return false
	_busy = true
	_t = 0.0
	_did_inject = false
	_heal_started = false
	_heal_done = false
	_healed = 0.0
	_heal_total = maxf(stim_heal_amount if heal_amount < 0.0 else heal_amount, 0.0)
	_reset_liquid()
	set_process(true)
	use_started.emit()
	_apply(0.0)
	return true

## Stops at once. HP that has not arrived yet is dropped unless `finish_heal` is true.
func cancel(finish_heal: bool = false) -> void:
	if not _busy:
		return
	if finish_heal and _healed < _heal_total:
		_give(_heal_total - _healed)
	_end()

func _ready() -> void:
	set_process(_busy)

func _exit_tree() -> void:
	_teardown()

func _process(delta: float) -> void:
	if not _busy:
		return
	_t += delta
	_apply(delta)

func _apply(_delta: float) -> void:
	var tl := get_timeline()
	var d: float = tl["anim_end"]
	var t_inject: float = tl["inject"]
	var heal_start: float = tl["heal_start"]
	var heal_end: float = tl["heal_end"]

	# ---- arm layer
	if _layer != null and is_instance_valid(_layer):
		var w := 0.0
		if stim_anim_enabled and _clip != null and _t < d:
			var w_in := 1.0 if stim_anim_blend_in <= 0.0 else smoothstep(0.0, stim_anim_blend_in, _t)
			var w_out := 1.0 if stim_anim_blend_out <= 0.0 else smoothstep(d, d - stim_anim_blend_out, _t)
			w = minf(w_in, w_out)
			_layer.clip_time = clampf(_t / d, 0.0, 1.0) * _clip.length
		_layer.weight = w
		# Head tips away from the needle: a quick flinch that settles while the dose goes in.
		var since := _t - t_inject
		var flinch := 0.0
		if since >= 0.0 and _t < d:
			flinch = smoothstep(0.0, 0.05, since) * (1.0 - smoothstep(0.08, 0.4, since) * 0.65) * w
		_layer.head_tilt = -_side * deg_to_rad(stim_head_flinch_degrees) * flinch
		# The hand is steered to the med port around the injection and released as the arm comes down.
		var lead := minf(0.22, t_inject)
		_layer.aim_weight = stim_hand_aim_strength * w * smoothstep(t_inject - lead, t_inject - 0.03, _t) * (1.0 - smoothstep(t_inject + 0.12, t_inject + 0.3, _t))
		_layer.plunge = _rig_height * stim_needle_depth * smoothstep(-0.07, 0.0, since)
		if _injector != null and is_instance_valid(_injector):
			var show_from := minf(0.08, d * 0.15)
			var hide_at := d - minf(0.1, d * 0.2)
			var vis := stim_anim_enabled and _t >= show_from and _t < hide_at
			_injector.visible = vis
			if vis:
				var pop := smoothstep(show_from, show_from + 0.09, _t) * smoothstep(hide_at, hide_at - 0.08, _t)
				_layer.injector_scale = _injector_base_scale() * lerpf(0.35, 1.0, pop)
		# The modifier only runs when the skeleton updates; nudge it so the layer also plays over a still pose.
		if _skel != null and _skel.get_bone_count() > 0:
			_skel.set_bone_pose_rotation(0, _skel.get_bone_pose_rotation(0))

	# ---- injection
	if not _did_inject and _t >= t_inject:
		_did_inject = true
		injected.emit()
		if stim_effects_enabled:
			_fire_vent()
	if _did_inject:
		_drain_liquid(smoothstep(0.0, 0.28, _t - t_inject))
		if stim_effects_enabled:
			_drive_light(_t - t_inject, _t - heal_start, heal_end - heal_start)

	# ---- gradual heal
	if _t >= heal_start and not _heal_done:
		if not _heal_started:
			_heal_started = true
			heal_started.emit(_heal_total)
			if stim_effects_enabled:
				_start_heal_fx()
		var u := 1.0 if stim_heal_duration <= 0.0 else clampf((_t - heal_start) / stim_heal_duration, 0.0, 1.0)
		var eased := lerpf(u, 1.0 - (1.0 - u) * (1.0 - u), stim_heal_ease_out)
		var want := _heal_total * eased
		if want > _healed:
			_give(want - _healed)
		if u >= 1.0:
			_heal_done = true
			heal_finished.emit(_heal_total)
	if _heal_started and stim_effects_enabled:
		_drive_heal_fx(_t - heal_start, maxf(heal_end - heal_start, 0.05))

	if _heal_done and _t >= heal_end + 0.45:
		_end()

func _give(amount: float) -> void:
	_healed += amount
	if heal_sink.is_valid():
		heal_sink.call(amount)
	heal_tick.emit(amount, _healed, _heal_total)

func _end() -> void:
	_busy = false
	set_process(false)
	if _layer != null and is_instance_valid(_layer):
		_layer.weight = 0.0
		_layer.head_tilt = 0.0
	if _injector != null and is_instance_valid(_injector):
		_injector.visible = false
	_stop_fx()
	use_finished.emit()

# ---------------------------------------------------------------- rig

func _bone(short: String) -> int:
	if _skel == null:
		return -1
	for i in _skel.get_bone_count():
		var n := _skel.get_bone_name(i)
		if n == short or n.ends_with(":" + short) or (n.begins_with("mixamorig") and n.ends_with("_" + short)):
			return i
	return -1

func _measure_rig() -> void:
	var lo := INF
	var hi := -INF
	for i in _skel.get_bone_count():
		var y := _skel.get_bone_global_rest(i).origin.y
		lo = minf(lo, y)
		hi = maxf(hi, y)
	# The head joint sits at the base of the skull; the helmet adds roughly a sixth on top.
	_rig_height = maxf((hi - lo) * 1.17, 0.001)
	_feet_y = lo

## Which clip track drives which bone, and how much of the layer each bone takes.
func _map_tracks() -> void:
	_layer.bone_tracks.clear()
	_layer.bone_share.clear()
	if _clip == null:
		return
	var arm := stim_injecting_hand
	var shares := {"Spine": 0.3, "Spine1": 0.6, "Spine2": 1.0, "Neck": 1.0, "Head": 1.0}
	for t in _clip.get_track_count():
		if _clip.track_get_type(t) != Animation.TYPE_ROTATION_3D:
			continue
		var bone_name := String(_clip.track_get_path(t).get_concatenated_subnames())
		var b := _skel.find_bone(bone_name)
		if b < 0:
			continue
		var short := bone_name.substr(bone_name.find("_") + 1) if bone_name.begins_with("mixamorig") else bone_name
		if short.contains(":"):
			short = short.substr(short.find(":") + 1)
		var share := 1.0
		if stim_anim_upper_body_only:
			if short.begins_with(arm):
				share = 1.0 # shoulder, arm, forearm, hand and fingers of the injecting side
			elif shares.has(short):
				share = float(shares[short])
			else:
				continue
		_layer.bone_tracks[b] = t
		_layer.bone_share[b] = share

# ---------------------------------------------------------------- injector

func _injector_base_scale() -> float:
	return stim_injector_length_ratio * _rig_height / StimPackModel.HEIGHT

func _build_injector() -> void:
	_injector = StimPackModel.build(stim_injector_glow)
	_injector.name = "StimInjectorInHand"
	_injector.visible = false
	_skel.add_child(_injector)
	_layer.injector = _injector
	_layer.injector_scale = _injector_base_scale()
	_layer.neck_offset = Vector3(stim_port_offset.x * _side, stim_port_offset.y, stim_port_offset.z) * _rig_height
	_layer.grip_offset = stim_grip_offset * _rig_height
	_layer.twist = deg_to_rad(stim_injector_twist_degrees)
	_layer.reach = UpperBodyLayer.GRIP_AT.distance_to(UpperBodyLayer.TIP_AT) * _injector_base_scale()
	_liquid = null
	for mi: MeshInstance3D in _injector.find_children("*", "MeshInstance3D", true, false):
		var m := mi.material_override as ShaderMaterial
		if m != null and m.get_shader_parameter(&"half_height") != null and m.get_shader_parameter(&"cross_len") != null:
			_liquid = mi
			_liquid_home_y = mi.position.y
			_liquid_half = float(m.get_shader_parameter(&"half_height"))
			break

func _reset_liquid() -> void:
	_drain_liquid(0.0)

## 0 = full dose, 1 = empty: the column shortens toward the needle.
func _drain_liquid(amount: float) -> void:
	if _liquid == null or not is_instance_valid(_liquid):
		return
	var s := lerpf(1.0, 0.06, clampf(amount, 0.0, 1.0))
	_liquid.scale = Vector3(1.0, s, 1.0)
	_liquid.position.y = _liquid_home_y - _liquid_half * (1.0 - s)

# ---------------------------------------------------------------- effects

func _fx_parent() -> Node3D:
	return _skel if _skel != null else _model_root

func _port_point() -> Vector3:
	if _skel == null or _layer == null or _layer.neck_bone < 0:
		return Vector3(0.0, _rig_height * 0.82, 0.0)
	return _layer.port_point(_skel)

func _dot() -> GradientTexture2D:
	if _dot_tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
		_dot_tex = GradientTexture2D.new()
		_dot_tex.gradient = g
		_dot_tex.fill = GradientTexture2D.FILL_RADIAL
		_dot_tex.fill_from = Vector2(0.5, 0.5)
		_dot_tex.fill_to = Vector2(1.0, 0.5)
		_dot_tex.width = 64
		_dot_tex.height = 64
	return _dot_tex

func _spark_material(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = _dot()
	m.albedo_color = Color(col.r * energy, col.g * energy, col.b * energy, 1.0)
	m.vertex_color_use_as_albedo = true
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return m

func _fade_ramp() -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.15, 0.7, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
	return g

## Short jets of vented gas where the needle went in.
func _fire_vent() -> void:
	var parent := _fx_parent()
	if parent == null or stim_vent_puff_count <= 0:
		return
	if _vent == null or not is_instance_valid(_vent):
		_vent = CPUParticles3D.new()
		_vent.name = "StimVent"
		_vent.one_shot = true
		_vent.emitting = false
		_vent.explosiveness = 0.9
		_vent.lifetime = 0.34
		_vent.local_coords = true
		var q := QuadMesh.new()
		q.size = Vector2.ONE * _rig_height * 0.024
		q.material = _spark_material(stim_glow_color.lerp(Color.WHITE, 0.55), 1.6)
		_vent.mesh = q
		_vent.spread = 38.0
		_vent.gravity = Vector3(0.0, _rig_height * 0.5, 0.0)
		_vent.initial_velocity_min = _rig_height * 0.35
		_vent.initial_velocity_max = _rig_height * 0.9
		_vent.damping_min = 2.0
		_vent.damping_max = 4.0
		_vent.scale_amount_min = 0.5
		_vent.scale_amount_max = 1.5
		_vent.color_ramp = _fade_ramp()
		parent.add_child(_vent)
	_vent.amount = stim_vent_puff_count
	_vent.position = _port_point()
	_vent.direction = Vector3(_side * 0.8, 0.55, -0.45).normalized()
	_vent.restart()
	_vent.emitting = true

func _drive_light(since_inject: float, since_heal: float, heal_len: float) -> void:
	var parent := _fx_parent()
	if parent == null or stim_light_energy <= 0.0:
		return
	if _light == null or not is_instance_valid(_light):
		_light = OmniLight3D.new()
		_light.name = "StimGlowLight"
		_light.light_color = stim_glow_color
		_light.omni_range = _rig_height * 0.75
		_light.omni_attenuation = 1.4
		_light.shadow_enabled = false
		parent.add_child(_light)
	# A sharp flash at the port, then a steady chest glow while the HP arrives.
	var flash := smoothstep(0.0, 0.04, since_inject) * (1.0 - smoothstep(0.05, 0.4, since_inject))
	var heal := 0.0
	if since_heal >= 0.0:
		heal = smoothstep(0.0, 0.08, since_heal) * (1.0 - smoothstep(heal_len, heal_len + 0.4, since_heal))
	_light.light_energy = stim_light_energy * maxf(flash, heal * 0.35)
	var chest := Vector3(0.0, _feet_y + _rig_height * 0.6, _rig_height * 0.12)
	_light.position = _port_point().lerp(chest, clampf(heal, 0.0, 1.0))

func _start_heal_fx() -> void:
	var parent := _fx_parent()
	if parent == null:
		return
	# Green wash over the body: an overlay pass, so the character's own materials are left alone.
	if stim_body_glow_strength > 0.0 and _model_root != null:
		if _wash_mat == null:
			var sh := Shader.new()
			sh.code = BODY_WASH_SHADER
			_wash_mat = ShaderMaterial.new()
			_wash_mat.shader = sh
		_wash_mat.set_shader_parameter(&"tint", stim_glow_color)
		_wash_mat.set_shader_parameter(&"strength", 0.0)
		_wash_meshes.clear()
		for mi: MeshInstance3D in _model_root.find_children("*", "MeshInstance3D", true, false):
			if _injector != null and (_injector == mi or _injector.is_ancestor_of(mi)):
				continue
			if mi.skin == null or mi.material_overlay != null:
				continue
			mi.material_overlay = _wash_mat
			_wash_meshes.append(mi)
	# Ring that opens at the feet.
	if _ring == null or not is_instance_valid(_ring):
		var sh2 := Shader.new()
		sh2.code = RING_SHADER
		_ring_mat = ShaderMaterial.new()
		_ring_mat.shader = sh2
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE * _rig_height * 1.5
		_ring = MeshInstance3D.new()
		_ring.name = "StimHealRing"
		_ring.mesh = plane
		_ring.material_override = _ring_mat
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(_ring)
	_ring_mat.set_shader_parameter(&"tint", stim_glow_color)
	_ring.position = Vector3(0.0, _feet_y + _rig_height * 0.012, 0.0)
	_ring.visible = true
	# Motes rising around the body.
	if stim_mote_count > 0:
		if _motes == null or not is_instance_valid(_motes):
			_motes = CPUParticles3D.new()
			_motes.name = "StimHealMotes"
			_motes.local_coords = true
			_motes.emitting = false
			var q := QuadMesh.new()
			q.size = Vector2.ONE * _rig_height * 0.03
			q.material = _spark_material(stim_glow_color.lerp(Color.WHITE, 0.25), 1.8)
			_motes.mesh = q
			_motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
			_motes.emission_ring_axis = Vector3.UP
			_motes.emission_ring_radius = _rig_height * 0.3
			_motes.emission_ring_inner_radius = _rig_height * 0.16
			_motes.emission_ring_height = _rig_height * 0.5
			_motes.direction = Vector3.UP
			_motes.spread = 12.0
			_motes.gravity = Vector3(0.0, _rig_height * 0.6, 0.0)
			_motes.initial_velocity_min = _rig_height * 0.35
			_motes.initial_velocity_max = _rig_height * 0.85
			_motes.scale_amount_min = 0.45
			_motes.scale_amount_max = 1.5
			_motes.color_ramp = _fade_ramp()
			parent.add_child(_motes)
		_motes.amount = stim_mote_count
		_motes.lifetime = maxf(stim_heal_duration, 0.2) * 1.2
		_motes.position = Vector3(0.0, _feet_y + _rig_height * 0.3, 0.0)
		_motes.restart()
		_motes.emitting = true

func _drive_heal_fx(since: float, heal_len: float) -> void:
	var u := clampf(since / heal_len, 0.0, 1.0)
	var fade := 1.0 - smoothstep(heal_len, heal_len + 0.4, since)
	if _wash_mat != null:
		var feet := _feet_y
		if _skel != null:
			feet = (_skel.global_transform * Vector3(0.0, _feet_y, 0.0)).y
		var world_h := _rig_height * (_skel.global_transform.basis.get_scale().y if _skel != null else 1.0)
		_wash_mat.set_shader_parameter(&"feet_y", feet)
		_wash_mat.set_shader_parameter(&"body_height", world_h)
		_wash_mat.set_shader_parameter(&"band", lerpf(-0.05, 1.15, u))
		_wash_mat.set_shader_parameter(&"strength", stim_body_glow_strength * smoothstep(0.0, 0.06, since) * fade)
	if _ring_mat != null:
		_ring_mat.set_shader_parameter(&"progress", clampf(since / (heal_len + 0.25), 0.0, 1.0))
		_ring_mat.set_shader_parameter(&"strength", 1.6 * fade)
	if _motes != null and is_instance_valid(_motes) and since >= heal_len:
		_motes.emitting = false

func _stop_fx() -> void:
	for mi in _wash_meshes:
		if is_instance_valid(mi) and mi.material_overlay == _wash_mat:
			mi.material_overlay = null
	_wash_meshes.clear()
	if _ring != null and is_instance_valid(_ring):
		_ring.visible = false
	if _motes != null and is_instance_valid(_motes):
		_motes.emitting = false
	if _light != null and is_instance_valid(_light):
		_light.light_energy = 0.0

func _teardown() -> void:
	_busy = false
	_stop_fx()
	_drop(_layer)
	_drop(_injector)
	_drop(_light)
	_drop(_ring)
	_drop(_motes)
	_drop(_vent)
	_layer = null
	_injector = null
	_liquid = null
	_light = null
	_ring = null
	_motes = null
	_vent = null
	_skel = null

## Frees a node this script made, if the scene has not freed it already.
func _drop(node: Variant) -> void:
	if node != null and is_instance_valid(node):
		(node as Node).queue_free()
