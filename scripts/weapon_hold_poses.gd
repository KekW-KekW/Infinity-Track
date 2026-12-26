extends Node
## Weapon hold poses: which idle stance Space Nomad uses while holding each of the 45 archetype weapons, and how the weapon
## sits in the hand for that stance. Standalone (preview only): nothing in the live game loads this script.
##
## A hold is an upper-body layer. Locomotion keeps driving hips and legs; every frame, after the AnimationPlayer, the arms,
## hands and (partly) the spine are blended to the hold clip. The layer fades out while an attack clip plays and back in after.
##
## Clips: "native:<name>" is a clip already inside spaceman_combat.glb; any other name is a baked clip looked up in
## hold_clip_folders (animations/weapon_holds from build_weapon_hold_animations.gd, animations/item_anims from the item thread).
##
## Use: var h = HoldPoses.new(); add_child(h); h.setup(player); h.set_weapon("greatsword", held_model_node)

const Models := preload("res://scripts/weapon_archetype_models.gd")

signal hold_changed(weapon_id: String, style: String, clip: String)

@export_group("Weapon Hold Poses")
@export var enable_weapon_holds: bool = true
## Folders searched for baked hold clips (<clip>.res), first hit wins.
@export var hold_clip_folders: PackedStringArray = PackedStringArray(["res://animations/weapon_holds", "res://animations/item_anims"])
## Seconds to blend into a hold after an attack clip or a weapon change, and out of it when an attack starts.
@export var hold_blend_in_time: float = 0.22
@export var hold_blend_out_time: float = 0.07
## How much of the hold clip the arms / the spine and neck take (0 = locomotion only, 1 = hold clip only).
@export_range(0.0, 1.0, 0.01) var hold_arm_weight: float = 1.0
@export_range(0.0, 1.0, 0.01) var hold_spine_weight: float = 0.6
## Playback speed of the hold clip's breathing loop.
@export var hold_anim_speed: float = 1.0
## While sprinting, one-handed holds let the free arm swing with the run (two-handed holds keep both arms on the weapon).
@export var free_arm_follows_locomotion: bool = true
## Extra rotation / offset / scale for every held weapon, on top of each style's own grip.
@export var global_grip_rotation_degrees: Vector3 = Vector3.ZERO
@export var global_grip_offset: Vector3 = Vector3.ZERO

## style -> how the weapon is held.
##   clip        hold clip (see the header)            two_handed  both arms stay on the weapon while running
##   aim         direction the weapon's long axis is locked to, in the player's facing space (x right, y up, z forward);
##               Vector3.ZERO = not locked, the weapon simply follows the hand (the mount's own convention applies)
##   axis / side the model's long axis and the axis that should face `side_to` (blades: +Y long, -X edge; guns: -X barrel, +Y top)
##   slide       where along its length the hand grips, as a fraction of the model's length (0 = at the model's origin)
var styles := {
	"one_hand_blade": {"clip": "native:sword_idle", "two_handed": false, "aim": Vector3(0.2, 0.5, 1.0), "axis": Vector3.UP,
		"side": Vector3.LEFT, "side_to": Vector3.DOWN, "label": "One-handed blade stance"},
	"two_hand_heavy": {"clip": "hold_two_hand_heavy", "two_handed": true, "aim": Vector3.ZERO, "label": "Two-handed heavy guard"},
	"polearm": {"clip": "hold_two_hand_heavy", "two_handed": true, "aim": Vector3(-0.25, 0.5, 1.0), "axis": Vector3.UP,
		"side": Vector3.LEFT, "side_to": Vector3.DOWN, "slide": 0.3, "label": "Two-handed polearm guard"},
	"scythe": {"clip": "hold_two_hand_heavy", "two_handed": true, "aim": Vector3(0.15, 0.55, 1.0), "axis": Vector3.UP,
		"side": Vector3.LEFT, "side_to": Vector3.FORWARD, "slide": 0.3, "label": "Two-handed reaper guard (blade out front, Dec 20 fix)"},
	"polearm_forward": {"clip": "hold_two_hand_heavy", "two_handed": true, "aim": Vector3(0.0, 0.22, 1.0), "axis": Vector3.UP,
		"side": Vector3.LEFT, "side_to": Vector3.DOWN, "slide": 0.35, "label": "Two-handed forward-angled polearm guard"},
	"fist_guard": {"clip": "hold_guard_right", "two_handed": false, "aim": Vector3(0.0, 0.25, 1.0), "axis": Vector3.UP,
		"side": Vector3.LEFT, "side_to": Vector3.DOWN, "label": "Raised fist guard"},
	"tonfa": {"clip": "hold_guard_right", "two_handed": false, "aim": Vector3(0.0, -1.0, 0.25), "axis": Vector3.UP,
		"side": Vector3.LEFT, "side_to": Vector3.BACK, "label": "Forearm guard"},
	"claws": {"clip": "hold_claws", "two_handed": true, "aim": Vector3(0.0, -0.2, 1.0), "axis": Vector3.UP,
		"side": Vector3.LEFT, "side_to": Vector3.DOWN, "label": "Claws-out prowl"},
	"throw_ready": {"clip": "hold_throw_ready_right", "two_handed": false, "aim": Vector3(0.0, 0.8, 0.6), "axis": Vector3.UP,
		"side": Vector3.LEFT, "side_to": Vector3.BACK, "label": "Throw-ready hand"},
	"throw_raised": {"clip": "hold_raised_right", "two_handed": false, "aim": Vector3(0.0, 0.22, 1.0), "axis": Vector3.UP,
		"side": Vector3.LEFT, "side_to": Vector3.DOWN, "slide": 0.38, "label": "Raised spear carry"},
	"ordnance": {"clip": "hold_throw_ready_right", "two_handed": false, "aim": Vector3(0.0, 1.0, 0.0), "axis": Vector3.UP,
		"side": Vector3.LEFT, "side_to": Vector3.BACK, "label": "Ordnance in hand, ready to lob"},
	"pistol": {"clip": "hold_pistol_ready", "two_handed": true, "aim": Vector3(0.0, 0.0, 1.0), "axis": Vector3.LEFT,
		"side": Vector3.UP, "side_to": Vector3.UP, "label": "Two-handed pistol ready"},
	"long_gun": {"clip": "rifle_aim_idle", "two_handed": true, "aim": Vector3(0.0, 0.0, 1.0), "axis": Vector3.LEFT,
		"side": Vector3.UP, "side_to": Vector3.UP, "label": "Shouldered long gun"},
	"heavy_tool": {"clip": "hold_carry_two", "two_handed": true, "aim": Vector3(0.0, -0.08, 1.0), "axis": Vector3.UP,
		"side": Vector3.LEFT, "side_to": Vector3.DOWN, "label": "Two-handed hip carry"},
	"bow": {"clip": "hold_pistol_aim", "two_handed": true, "aim": Vector3(0.0, 1.0, 0.0), "axis": Vector3.UP,
		"side": Vector3.LEFT, "side_to": Vector3.BACK, "label": "Bow arm out"},
}

## weapon id -> [style, status]. "matched" = the stance was made for this kind of weapon; "stand-in" = closest local clip.
## Dec 16 (user): every tier 3 / 4 / 5 weapon is two-handed (tier 5 = chainsaw, whip, kusarigama, harpoon, boomerang, bow,
## pistol, machine gun, shotgun, grenade launcher, sniper rifle). Thrown ones hold two-handed until thrown.
var weapon_styles := {
	"katana": ["one_hand_blade", "matched"], "rapier": ["one_hand_blade", "matched"], "scimitar": ["one_hand_blade", "matched"],
	"cleaver": ["one_hand_blade", "matched"], "machete": ["one_hand_blade", "matched"], "morning_star": ["two_hand_heavy", "matched"],
	"club": ["one_hand_blade", "matched"],
	"greatsword": ["two_hand_heavy", "matched"], "zweihander": ["two_hand_heavy", "matched"],
	"fire_axe": ["two_hand_heavy", "matched"], "battleaxe": ["two_hand_heavy", "matched"], "sledgehammer": ["two_hand_heavy", "matched"],
	"scythe": ["scythe", "stand-in"], "trident": ["polearm_forward", "stand-in"], "glaive": ["polearm_forward", "stand-in"], "lance": ["polearm", "stand-in"],
	"tonfa": ["tonfa", "matched"], "katar": ["fist_guard", "matched"], "claws": ["claws", "matched"],
	"nunchaku": ["one_hand_blade", "stand-in"], "kusarigama": ["two_hand_heavy", "stand-in"], "whip": ["two_hand_heavy", "stand-in"],
	"chainsaw": ["heavy_tool", "stand-in"],
	"throwing_knife": ["throw_ready", "matched"], "shuriken": ["throw_ready", "matched"], "kunai": ["throw_ready", "matched"],
	"dart": ["throw_ready", "matched"], "chakram": ["throw_ready", "matched"], "boomerang": ["heavy_tool", "stand-in"],
	"bolas": ["throw_ready", "stand-in"], "caltrops": ["ordnance", "matched"],
	"tomahawk": ["throw_ready", "matched"], "throwing_club": ["throw_ready", "matched"],
	"javelin": ["throw_raised", "stand-in"], "pilum": ["throw_raised", "stand-in"], "harpoon": ["polearm", "stand-in"],
	"frag_grenade": ["ordnance", "matched"], "flashbang": ["ordnance", "matched"], "smoke_grenade": ["ordnance", "matched"],
	"incendiary_grenade": ["ordnance", "matched"], "molotov": ["ordnance", "matched"], "pipe_bomb": ["ordnance", "matched"],
	"dynamite": ["ordnance", "matched"],
	"pistol": ["pistol", "matched"], "six_shooter": ["pistol", "matched"], "machine_gun": ["long_gun", "matched"], "shotgun": ["long_gun", "matched"],
	"grenade_launcher": ["long_gun", "matched"], "sniper_rifle": ["long_gun", "matched"],
	"bow": ["bow", "stand-in"],
}

var weapon_id: String = ""
var style: String = ""
var _player: Node
var _anim: AnimationPlayer
var _skel: Skeleton3D
var _clip: Animation
var _clip_name: String = ""
var _tracks: Dictionary = {} # bone index -> rotation track
var _weights: Dictionary = {} # bone index -> group ("arm_r" | "arm_l" | "spine")
var _time: float = 0.0
var _blend: float = 0.0
var _cache: Dictionary = {}
var _held: Node3D
var _held_scale: Vector3 = Vector3.ONE
var _held_len: float = 1.0

func _init() -> void:
	process_priority = 950 # after the AnimationPlayer and the player script

func setup(player: Node) -> void:
	_player = player
	var visual := player.get_node_or_null("Visual")
	if visual == null:
		return
	_anim = visual.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_skel = visual.find_child("Skeleton3D", true, false) as Skeleton3D
	if _skel == null:
		return
	_weights.clear()
	for i in _skel.get_bone_count():
		var n := _skel.get_bone_name(i)
		var k := n.find("_")
		var short := n.substr(k + 1) if k >= 0 else n
		if short.begins_with("Right") and (short.contains("Arm") or short.contains("Hand") or short.contains("Shoulder")):
			_weights[i] = "arm_r"
		elif short.begins_with("Left") and (short.contains("Arm") or short.contains("Hand") or short.contains("Shoulder")):
			_weights[i] = "arm_l"
		elif short in ["Spine", "Spine1", "Spine2", "Neck"]:
			_weights[i] = "spine"

func style_of(id: String) -> String:
	return str((weapon_styles.get(id, ["one_hand_blade", "stand-in"]) as Array)[0])

func status_of(id: String) -> String:
	return str((weapon_styles.get(id, ["one_hand_blade", "stand-in"]) as Array)[1])

func label_of(id: String) -> String:
	return str((styles.get(style_of(id), {}) as Dictionary).get("label", ""))

func clip_of(id: String) -> String:
	return str((styles.get(style_of(id), {}) as Dictionary).get("clip", ""))

func is_two_handed(id: String) -> bool:
	return bool((styles.get(style_of(id), {}) as Dictionary).get("two_handed", false))

## Selects the hold for a weapon ("" = none) and seats `held` (the weapon model inside the hand mount) for that stance.
func set_weapon(id: String, held: Node3D = null) -> void:
	weapon_id = id
	style = style_of(id) if id != "" else ""
	_clip = null
	_clip_name = ""
	_tracks.clear()
	_blend = 0.0
	if id == "" or _skel == null:
		return
	var st: Dictionary = styles.get(style, {})
	_clip_name = str(st.get("clip", ""))
	_clip = _load_clip(_clip_name)
	if _clip != null:
		for t in _clip.get_track_count():
			if _clip.track_get_type(t) != Animation.TYPE_ROTATION_3D:
				continue
			var b := _skel.find_bone(String(_clip.track_get_path(t).get_concatenated_subnames()))
			if b >= 0 and _weights.has(b):
				_tracks[b] = t
	_held = held
	if held != null:
		_held_scale = held.scale
		_held_len = Models.bounds(held).get_longest_axis_size()
		held.rotation_degrees = global_grip_rotation_degrees
		held.position = global_grip_offset
		_seat_weapon()
	hold_changed.emit(id, style, _clip_name)

func _load_clip(clip_name: String) -> Animation:
	if clip_name == "":
		return null
	if _cache.has(clip_name):
		return _cache[clip_name]
	var a: Animation = null
	if clip_name.begins_with("native:"):
		var n := StringName(clip_name.substr(7))
		if _anim != null and _anim.has_animation(n):
			a = _anim.get_animation(n)
	else:
		for folder in hold_clip_folders:
			var p := "%s/%s.res" % [folder, clip_name]
			if ResourceLoader.exists(p):
				a = load(p) as Animation
				break
	_cache[clip_name] = a
	return a

func _process(delta: float) -> void:
	if _skel == null or _clip == null or not enable_weapon_holds or _player == null:
		return
	var busy := Time.get_ticks_msec() < int(_player.get("action_clip_until_msec")) or bool(_player.get("is_rolling"))
	var target := 0.0 if busy else 1.0
	var rate := delta / maxf(hold_blend_out_time if busy else hold_blend_in_time, 0.01)
	_blend = move_toward(_blend, target, rate)
	if _blend <= 0.001:
		_release_weapon()
		return
	_time = fposmod(_time + delta * hold_anim_speed, maxf(_clip.length, 0.05))
	var two := bool((styles.get(style, {}) as Dictionary).get("two_handed", false))
	var moving := false
	if free_arm_follows_locomotion and not two and _player is CharacterBody3D:
		var v := (_player as CharacterBody3D).velocity
		moving = Vector2(v.x, v.z).length() > 1.0
	for b in _tracks:
		var group: String = _weights[b]
		var w := hold_spine_weight if group == "spine" else hold_arm_weight
		if moving and group == "arm_l":
			w = 0.0
		w *= _blend
		if w <= 0.0:
			continue
		var q: Quaternion = _clip.rotation_track_interpolate(_tracks[b], _time)
		_skel.set_bone_pose_rotation(b, _skel.get_bone_pose_rotation(b).slerp(q, w))
	_seat_weapon()

## Locks the weapon's long axis to the style's aim direction (so a rifle points down range whatever the wrist does) and
## slides the grip along the weapon. Styles without an aim leave the weapon to follow the hand.
func _seat_weapon() -> void:
	if _held == null or not is_instance_valid(_held) or _player == null:
		return
	var st: Dictionary = styles.get(style, {})
	var aim: Vector3 = st.get("aim", Vector3.ZERO)
	if aim == Vector3.ZERO or not enable_weapon_holds:
		return
	var f: Vector3 = _player.call("get_facing_direction") if _player.has_method("get_facing_direction") else Vector3.FORWARD
	var right := f.cross(Vector3.UP).normalized()
	var to_world := func(v: Vector3) -> Vector3: return (right * v.x + Vector3.UP * v.y + f * v.z).normalized()
	var axis: Vector3 = st.get("axis", Vector3.UP)
	var side: Vector3 = st.get("side", Vector3.LEFT)
	var d: Vector3 = to_world.call(aim)
	var u: Vector3 = to_world.call(st.get("side_to", Vector3.DOWN))
	u = (u - d * u.dot(d))
	if u.length_squared() < 0.0001:
		u = d.cross(right)
	u = u.normalized()
	var model := Basis(axis, side, axis.cross(side))
	var world := Basis(d, u, d.cross(u))
	var locked := (world * model.inverse()).orthonormalized()
	var parent := _held.get_parent() as Node3D
	var local := (parent.global_basis.orthonormalized().inverse() * locked).get_rotation_quaternion()
	_held.quaternion = _held.quaternion.slerp(local, clampf(_blend, 0.0, 1.0)) if _blend < 0.999 else local
	_held.scale = _held_scale
	_held.position = global_grip_offset - (_held.basis.orthonormalized() * axis) * float(st.get("slide", 0.0)) * _held_len * _held_scale.x * _blend

## During an attack clip the weapon goes back to following the hand, as the swing animations expect.
func _release_weapon() -> void:
	if _held == null or not is_instance_valid(_held):
		return
	_held.rotation_degrees = global_grip_rotation_degrees
	_held.scale = _held_scale
	_held.position = global_grip_offset
