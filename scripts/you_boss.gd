extends CharacterBody3D
## "You": the boss of the You Boss Car (you_boss_car_1). A 1:1 copy of the player: same model, scale, class colours and hat,
## the weapon the player held one car earlier (RunManager.previous_car_build), the player's own run speed and dodge roll,
## and that weapon's attacks: the Laser Light Blade chain, the tier 1-4 melee chains (WeaponArchetypeCombat.CHAINS with the
## same hit windows), the other melee archetypes, guns / bow / thrown weapons / lobbed explosives, and staff spells.
##
## Flow: he sits on the station bench (Space Nomad's own bench pose). begin_intro(): he stands, looks the player up and
## down, nods, and draws the weapon; then he fights. A blade_target like every other boss (take_hit / get_hit_center / alive).
## The car owns the HUD, the cutscene camera and the damage to the player (hit_player carries a fraction of max HP).

signal defeated(enemy: Node3D)
signal hit_player(source: Node3D, damage_fraction: float)
signal hp_changed(hp: float, max_hp: float)
signal intro_started
signal intro_finished
signal provoked
## Laser Light Blade swing: the car draws its own slash arc for it.
signal slash_arc(origin: Vector3, facing: Vector3, dir_sign: float)

const CharacterRoster := preload("res://scripts/character_roster.gd")
const WeaponDrops := preload("res://scripts/weapon_drops.gd")
const SpellSystem := preload("res://scripts/spell_system.gd")
const Combat := preload("res://scripts/weapon_archetype_combat.gd")
const Fx := preload("res://scripts/weapon_archetype_projectile.gd")
const INVENTORY_META_KEY := "infinity_train_inventory_state"
const MODEL_PATH := "res://assets/spaceman_3d/spaceman_combat.glb"
const CLASS_GEAR_PATH := "res://scripts/class_gear.gd"
const DEFAULT_BLADE_MODEL := "res://assets/weapons/laser_light_blade.glb"
const CLIP_DIRS: PackedStringArray = ["res://animations/mixamo_baked/%s.res", "res://animations/item_anims/%s.res"]
const BULLET_GUNS := ["pistol", "six_shooter", "machine_gun", "shotgun", "sniper_rifle"]
const STAFF_COLORS := {
	"fire": Color(1.0, 0.42, 0.08), "ice": Color(0.6, 0.92, 1.0), "frozen": Color(0.6, 0.92, 1.0),
	"earth": Color(0.1, 0.5, 0.14), "water": Color(0.2, 0.55, 1.0), "electricity": Color(1.0, 0.92, 0.25),
	"cosmic": Color(0.62, 0.38, 1.0), "poison": Color(0.35, 1.0, 0.2),
}

enum St { SIT, INTRO, FIGHT, DEAD }
enum Intro { NONE, STAND, LOOK, NOD, DRAW, DONE }

@export_group("Body")
@export var max_hp: float = 40.0
@export var hit_radius: float = 0.4
@export var relic_drop_count: int = 1

@export_group("Bench Intro")
## Where he stands up to, measured from the bench seat in the seat's own facing (z = forward off the bench).
@export var stand_offset: Vector3 = Vector3(0.0, 0.0, 1.25)
@export var intro_stand_time: float = 1.1
@export var intro_look_time: float = 1.9
@export var intro_nod_time: float = 0.95
@export var intro_draw_time: float = 1.25
@export var intro_look_up_degrees: float = 14.0
@export var intro_look_down_degrees: float = 30.0
@export var intro_nod_degrees: float = 15.0
## Share of the draw (0..1) at which the weapon appears in his hand.
@export_range(0.05, 0.95, 0.05) var intro_draw_reveal: float = 0.4
@export var draw_clip_names: PackedStringArray = PackedStringArray(["sword_enter"])

@export_group("Fight")
## Player HP lost per 1.0 of weapon damage, as a fraction of max HP (the Laser Light Blade deals 1.0).
@export_range(0.005, 0.5, 0.005) var damage_fraction_per_point: float = 0.06
@export var attack_pause_min: float = 0.2
@export var attack_pause_max: float = 0.6
## Rest after a finished chain: the opening to punish him.
@export var post_combo_pause: float = 0.9
@export_range(0.0, 1.0, 0.05) var dodge_chance: float = 0.45
## He may roll when the player starts an attack within this distance.
@export var dodge_trigger_range: float = 3.8
@export var roll_min_interval: float = 1.6
@export var hit_stagger_time: float = 0.16
@export var finisher_damage_mult: float = 1.25
@export var chain_reach_slack: float = 1.15

@export_group("Fight: Ranged")
@export var ranged_keep_distance: float = 9.0
@export var ranged_min_distance: float = 5.0
@export var ranged_burst_size: int = 4
@export var ranged_reload_pause: float = 1.5
@export var ranged_min_windup: float = 0.22
@export var strafe_switch_time: float = 1.4
@export var projectile_hit_radius: float = 0.6
@export var projectile_speed_cap: float = 38.0
@export var shotgun_pellets: int = 5
@export var shotgun_spread_degrees: float = 9.0
@export var lob_flight_time: float = 0.85
@export var lob_max_fuse: float = 1.1
@export var lob_max_radius: float = 3.5
@export var staff_spell_damage: float = 1.6
@export var staff_cast_cooldown: float = 1.3
@export var staff_orb_speed: float = 15.0

@export_group("Fight: Laser Light Blade (same numbers as the cars)")
@export var blade_attack_cooldown: float = 0.65
@export var blade_damage: float = 1.0
@export var blade_reach: float = 2.4
@export var blade_hit_delay: float = 0.14
@export var blade_half_angle_degrees: float = 70.0
@export var blade_anim_names: PackedStringArray = PackedStringArray(["sword_regular_a", "sword_regular_b"])
@export var blade_finisher_clip: String = "sword_dash"
@export var blade_finisher_lunge: float = 1.5

@export_group("Fight: Melee Combo Timing (same as WeaponArchetypeCombat)")
@export var tier_total: PackedFloat32Array = PackedFloat32Array([0.65, 0.80, 1.15, 1.80])
@export var tier_strike_start: PackedFloat32Array = PackedFloat32Array([0.10, 0.16, 0.30, 0.55])
@export var tier_strike_end: PackedFloat32Array = PackedFloat32Array([0.28, 0.38, 0.55, 0.80])
@export var tier_finisher_recovery: PackedFloat32Array = PackedFloat32Array([0.85, 1.00, 1.40, 2.10])
@export var chain_reset_idle: float = 0.5
@export_range(0.0, 1.0, 0.05) var clip_end_in_recovery: float = 0.35

@export_group("Room: No Elements")
## True = no element affects him: no 1.5x triangle, no Chill / Freeze / Shatter, no Poison (Elements.is_neutral).
@export var element_neutral: bool = true

@export_group("Fight: Self-Destruct (second half)")
@export var self_destruct_enabled: bool = true
## Starts below this share of his max HP.
@export_range(0.05, 1.0, 0.05) var self_destruct_hp_fraction: float = 0.5
## Seconds from the first warning to the blast.
@export_range(1.0, 8.0, 0.1) var self_destruct_windup: float = 3.0
## HP the blast takes from the player anywhere on the map (a roll's i-frames at the moment of the blast still dodge it).
@export var self_destruct_damage: float = 50.0
## Minimum seconds between blasts (the first one comes self_destruct_first_delay after crossing the threshold).
@export var self_destruct_interval: float = 14.0
@export var self_destruct_first_delay: float = 1.5
@export var self_destruct_light_energy: float = 9.0

signal self_destruct_started(windup: float)
signal self_destruct_fired

var hp: float = 40.0
var alive: bool = true
var state: int = St.SIT
var intro_phase: int = Intro.NONE

var car: Node3D
var player: CharacterBody3D
var build: Dictionary = {}
var seat_position: Vector3 = Vector3.ZERO
var seat_yaw: float = 0.0
## Platform floor he may walk on: x range and z range (world).
var arena_x: Vector2 = Vector2(-1.2, 6.8)
var arena_z: Vector2 = Vector2(-4.0, 70.0)

var visual: Node3D
var skeleton: Skeleton3D
var anim: AnimationPlayer
var mount: Node3D
var weapon_visual: Node3D
var mgr: Node

var _eq: Dictionary = {}
var _arch: String = ""
var _rarity: int = 0
var _element: String = ""
var _kind: String = "blade" # blade / melee / ranged / lob / staff
var _steps: Array = []
var _attack_range: float = 2.0
var _weapon_color: Color = Color(1.0, 0.35, 0.15)
var _shot: Dictionary = {}

var _t: float = 0.0
var _busy_until: float = 0.0
var _sd_t: float = -1.0 # >= 0 while he is charging the self-destruct
var _sd_next: float = -1.0
var _sd_ring: MeshInstance3D
var _atk: Dictionary = {}
var _chain_i: int = 0
var _chain_end: float = -10.0
var _side: float = 1.0
var _lunge: Vector3 = Vector3.ZERO
var _lunge_until: float = 0.0
var _rolling: bool = false
var _roll_end: float = 0.0
var _roll_dir: Vector3 = Vector3.ZERO
var _next_roll: float = 0.0
var _invuln_until: float = 0.0
var _seen_player_attack: int = 0
var _strafe: float = 1.0
var _strafe_until: float = 0.0
var _burst_left: int = 0
var _pending_shots: Array = []
var _projectiles: Array = []
var _lobs: Array = []
var _intro_t: float = 0.0
var _head_bone: int = -1
var _head_pitch: float = 0.0
var _drawn: bool = false
var _clips: Dictionary = {}
var _roll_clip: StringName = &""
var _hit_light: OmniLight3D
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)

# the player's own movement numbers (read from the player node in setup)
var _p_speed: float = 6.5
var _p_accel: float = 22.0
var _p_decel: float = 30.0
var _p_turn: float = 12.0
var _p_roll_speed: float = 11.0
var _p_roll_duration: float = 0.4
var _p_roll_cooldown: float = 0.35
var _p_roll_iframes: int = 13
var _p_roll_blend: float = 0.06
var _p_blend: float = 0.15

func setup(the_car: Node3D, the_player: CharacterBody3D, the_build: Dictionary) -> void:
	car = the_car
	player = the_player
	build = the_build

func _ready() -> void:
	add_to_group("blade_target")
	hp = max_hp
	position = seat_position
	_read_player_numbers()
	_build_body()
	_resolve_weapon()
	_build_weapon()
	_plan_moveset()
	_sit()

func _pget(key: String, fallback: Variant) -> Variant:
	if player == null:
		return fallback
	var v: Variant = player.get(key)
	return fallback if v == null else v

func _read_player_numbers() -> void:
	_p_speed = float(_pget("move_speed", _p_speed))
	_p_accel = float(_pget("move_accel", _p_accel))
	_p_decel = float(_pget("move_decel", _p_decel))
	_p_turn = float(_pget("turn_smoothness", _p_turn))
	_p_roll_speed = float(_pget("roll_speed", _p_roll_speed))
	_p_roll_duration = float(_pget("roll_duration", _p_roll_duration))
	_p_roll_cooldown = float(_pget("roll_cooldown", _p_roll_cooldown))
	_p_roll_iframes = int(_pget("roll_i_frames", _p_roll_iframes))
	_p_roll_blend = float(_pget("roll_anim_blend_in", _p_roll_blend))
	_p_blend = float(_pget("anim_blend_time", _p_blend))

# ---------------------------------------------------------------- body: the player's model, colours, hat

func _build_body() -> void:
	visual = Node3D.new()
	visual.name = "Visual"
	add_child(visual)
	var ps := load(MODEL_PATH) as PackedScene
	if ps != null:
		var model := ps.instantiate() as Node3D
		model.name = "SpacemanModel"
		var src := player.get_node_or_null("Visual/SpacemanModel") as Node3D if player != null else null
		model.scale = src.scale if src != null else Vector3.ONE * 1.8
		visual.add_child(model)
	var pc := player.get_node_or_null("CollisionShape3D") as CollisionShape3D if player != null else null
	var cs := CollisionShape3D.new()
	if pc != null and pc.shape != null:
		cs.shape = pc.shape
		cs.position = pc.position
	else:
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.35
		cyl.height = 1.8
		cs.shape = cyl
		cs.position = Vector3(0.0, 0.9, 0.0)
	add_child(cs)
	# Walks on the same floor and against the same walls as the player, but is no wall himself: blades and bullets
	# reach him through the blade_target group, and a soft push keeps the two bodies apart.
	collision_layer = 0
	collision_mask = player.collision_mask if player != null else 1
	skeleton = visual.find_child("Skeleton3D", true, false) as Skeleton3D
	anim = visual.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if skeleton != null:
		for b in skeleton.get_bone_count():
			if skeleton.get_bone_name(b).to_lower().ends_with("head"):
				_head_bone = b
				break
	if anim != null:
		anim.mixer_applied.connect(_on_mixer_applied)
		for n in ["idle", "sprint_loop", "crouch_idle"]:
			if anim.has_animation(n):
				anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
		var roll_path := str(_pget("roll_anim_path", ""))
		if roll_path != "" and ResourceLoader.exists(roll_path):
			var clip := load(roll_path) as Animation
			if clip != null:
				if not anim.has_animation_library(&"nomad"):
					anim.add_animation_library(&"nomad", AnimationLibrary.new())
				var lib := anim.get_animation_library(&"nomad")
				if not lib.has_animation(&"roll"):
					lib.add_animation(&"roll", clip)
				_roll_clip = &"nomad/roll"
	_apply_rim()
	var profile: Dictionary = build.get("character", {})
	if profile.is_empty() and player != null and player.has_method("_resolve_active_character_profile"):
		profile = player.call("_resolve_active_character_profile")
	_apply_palette(profile)
	_apply_hat(profile)
	_hit_light = OmniLight3D.new()
	_hit_light.light_energy = 0.0
	_hit_light.omni_range = 3.0
	_hit_light.position = Vector3(0.0, 1.1, 0.0)
	add_child(_hit_light)

## Same cool rim the player's model wears (player.gd _setup_character_rim).
func _apply_rim() -> void:
	var rim_shader := Shader.new()
	rim_shader.code = """shader_type spatial;
render_mode blend_add, unshaded, cull_back, depth_draw_never;
void fragment() {
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.4);
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float top_bias = smoothstep(-0.2, 0.85, wn.y) * 0.75 + 0.25;
	ALBEDO = vec3(0.42, 0.68, 0.95) * fresnel * top_bias * 0.52;
	ALPHA = fresnel * 0.52;
}
"""
	var rim_mat := ShaderMaterial.new()
	rim_mat.shader = rim_shader
	for n in visual.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		mi.material_overlay = rim_mat
		for s in mi.mesh.get_surface_count():
			var orig := mi.get_active_material(s)
			if orig is StandardMaterial3D:
				var dup := (orig as StandardMaterial3D).duplicate() as StandardMaterial3D
				dup.rim_enabled = true
				dup.rim = 0.55
				dup.rim_tint = 0.2
				mi.set_surface_override_material(s, dup)

## Class look, as player.gd _apply_class_palette does it: classes with a "look" get the sculpted outfit and body repaint
## (class_gear.gd), classes with a "palette" the split neon material. Space Nomad has neither and stays as he is.
func _apply_palette(profile: Dictionary) -> void:
	var pal: Variant = profile.get("palette", null)
	var look: Variant = profile.get("look", null)
	if not (pal is Dictionary) and not (look is Dictionary):
		return
	var gear: Script = load(CLASS_GEAR_PATH) as Script if ResourceLoader.exists(CLASS_GEAR_PATH) else null
	if gear == null:
		look = null
		if not (pal is Dictionary):
			return
	else:
		gear.call("apply", visual, profile)
	for n in visual.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.name.begins_with("ClassGear") or mi.get_parent().name == "Rest":
			continue # outfit pieces keep their own materials
		if look is Dictionary and mi.skin == null:
			continue # the body repaint is for the skinned suit only
		for s in mi.mesh.get_surface_count():
			var tex: Texture2D = null
			var orig := mi.get_active_material(s)
			if orig is StandardMaterial3D:
				tex = (orig as StandardMaterial3D).albedo_texture
			if look is Dictionary:
				mi.set_surface_override_material(s, gear.call("make_body_material", look, tex))
			else:
				mi.set_surface_override_material(s, CharacterRoster.make_split_material(pal, tex))

## Pointed class hat (Wizard), built like player.gd _apply_class_hat.
func _apply_hat(profile: Dictionary) -> void:
	var hat: Variant = profile.get("hat", null)
	if not (hat is Dictionary) or skeleton == null or _head_bone < 0:
		return
	var att := BoneAttachment3D.new()
	att.name = "ClassHat"
	skeleton.add_child(att)
	att.bone_idx = _head_bone
	var mat := StandardMaterial3D.new()
	mat.albedo_color = hat.get("color", Color(0.05, 0.2, 0.8))
	mat.emission_enabled = true
	mat.emission = hat.get("glow", Color(0.1, 0.4, 1.0))
	mat.emission_energy_multiplier = 0.9
	mat.metallic = 0.3
	mat.roughness = 0.45
	var root := Node3D.new()
	att.add_child(root)
	var frame := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-float(hat.get("tilt_back_deg", 12.0)))), hat.get("offset", Vector3(0, 0.93, -0.008)))
	root.transform = skeleton.get_bone_global_rest(_head_bone).affine_inverse() * frame
	var h := float(hat.get("height", 0.34))
	var cone := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.004
	cm.bottom_radius = float(hat.get("radius", 0.105))
	cm.height = h
	cone.mesh = cm
	cone.material_override = mat
	cone.position.y = h * 0.5
	root.add_child(cone)
	var brim := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = float(hat.get("brim_radius", 0.17))
	bm.bottom_radius = bm.top_radius
	bm.height = 0.012
	brim.mesh = bm
	brim.material_override = mat
	root.add_child(brim)

# ---------------------------------------------------------------- weapon: the one from one car earlier

func _resolve_weapon() -> void:
	var eq: Variant = build.get("equipped_weapon", {})
	if not (eq is Dictionary) or (eq as Dictionary).is_empty():
		# launched directly (no car before this one): the build the player has right now
		if Engine.has_meta(INVENTORY_META_KEY) and Engine.get_meta(INVENTORY_META_KEY) is Dictionary:
			eq = (Engine.get_meta(INVENTORY_META_KEY) as Dictionary).get("equipped_weapon", {})
	_eq = (eq as Dictionary).duplicate(true) if eq is Dictionary else {}
	if _eq.is_empty():
		_eq = {"id": "laser_light_blade", "model_path": DEFAULT_BLADE_MODEL}
	_arch = str(_eq.get("archetype", ""))
	_rarity = clampi(int(_eq.get("rarity", 0)), 0, 4)
	_element = str(_eq.get("element", ""))
	mgr = WeaponDrops.manager()
	if _arch != "" and not bool(mgr.call("has_weapon", _arch)):
		_arch = ""

## The weapon table is shared with the player's own combat, which keeps its rarity / element on it: ask in his, then put
## the player's back.
func _mq(method: String, args: Array = []) -> Variant:
	var r0: Variant = mgr.get("active_rarity")
	var e0: Variant = mgr.get("active_element")
	mgr.set("active_rarity", _rarity)
	mgr.set("active_element", _element)
	var out: Variant = mgr.callv(method, args)
	mgr.set("active_rarity", r0)
	mgr.set("active_element", e0)
	return out

func _build_weapon() -> void:
	var parent: Node3D = visual
	if skeleton != null and player != null and player.has_method("_find_right_hand_bone_name"):
		var bone := str(player.call("_find_right_hand_bone_name", skeleton))
		if bone != "":
			var att := BoneAttachment3D.new()
			att.name = "RightHandAttachment"
			skeleton.add_child(att)
			att.bone_name = bone
			parent = att
	mount = Node3D.new()
	mount.name = "WeaponGripMount"
	mount.position = _pget("weapon_hand_offset", Vector3(0.012, 0.036, 0.012))
	mount.rotation_degrees = _pget("weapon_hand_rotation_degrees", Vector3(0.0, 20.0, -100.0))
	mount.scale = Vector3.ONE * maxf(float(_pget("weapon_hand_scale", 0.4)), 0.01)
	mount.visible = false
	parent.add_child(mount)
	var holder := Node3D.new()
	holder.name = "EquippedWeapon"
	mount.add_child(holder)
	weapon_visual = holder
	if _arch != "":
		var model: Node3D = _mq("build_model", [_arch])
		if model != null:
			model.scale = Vector3.ONE * maxf(float(_pget("archetype_weapon_scale", 1.4)), 0.05)
			holder.add_child(model)
		_weapon_color = _mq("trail_color", [_arch])
		return
	if str(_eq.get("staff", "")) != "":
		var staff: Node3D = SpellSystem.build_staff_model(str(_eq.get("staff", "")))
		if staff != null:
			var sc := maxf(float(_pget("staff_hand_scale", 2.5)), 0.05)
			staff.scale = Vector3.ONE * sc
			staff.position = Vector3(0.0, float(_pget("staff_grip_shift", 0.0)) * sc, 0.0)
			holder.add_child(staff)
		_weapon_color = STAFF_COLORS.get(str(_eq.get("staff", "")).to_lower(), Color(0.62, 0.38, 1.0))
		return
	var path := str(_eq.get("model_path", DEFAULT_BLADE_MODEL))
	if path == "" or not ResourceLoader.exists(path):
		path = DEFAULT_BLADE_MODEL
	var bps := load(path) as PackedScene if ResourceLoader.exists(path) else null
	if bps != null:
		var blade := bps.instantiate() as Node3D
		blade.rotation.z = deg_to_rad(-23.4) # same grip normalisation as player.gd
		blade.position = Vector3(-0.042, 0.432, 0.0)
		holder.add_child(blade)
		if player != null and player.has_method("_apply_laser_blade_glow"):
			player.call("_apply_laser_blade_glow", blade)
	var el := get_node_or_null("/root/Elements")
	if el != null and el.has_method("blade_light_color"):
		_weapon_color = el.call("blade_light_color")
	var glow := OmniLight3D.new()
	glow.name = "LaserEdgeLight"
	glow.position = Vector3(-0.08, 0.54, 0.0)
	glow.light_color = _weapon_color
	glow.light_energy = 0.72
	glow.omni_range = 1.35
	holder.add_child(glow)

# ---------------------------------------------------------------- moveset plan

func _plan_moveset() -> void:
	_steps.clear()
	if _arch == "":
		if str(_eq.get("staff", "")) != "":
			_kind = "staff"
			_shot = {"cooldown": staff_cast_cooldown, "windup": 0.35, "speed": staff_orb_speed, "damage": staff_spell_damage,
				"range": 26.0, "clips": ["spell_shoot", "magic_2h_cast"], "orb": true}
			_attack_range = ranged_keep_distance
			return
		_kind = "blade"
		var arc := {"shape": "arc", "reach": blade_reach, "half_angle": blade_half_angle_degrees}
		for n in blade_anim_names:
			_steps.append({"clips": [str(n)], "total": blade_attack_cooldown, "s0": blade_hit_delay, "s1": blade_hit_delay + 0.1,
				"hb": arc, "damage": blade_damage, "fin": false, "lunge": 0.0, "rehit": -1.0, "speed": 1.0, "blade": true})
		_steps.append({"clips": [blade_finisher_clip, str(blade_anim_names[0]) if blade_anim_names.size() > 0 else "sword_attack"],
			"total": blade_attack_cooldown * 1.35, "s0": blade_hit_delay + 0.06, "s1": blade_hit_delay + 0.22, "hb": arc,
			"damage": blade_damage * finisher_damage_mult, "fin": true, "lunge": blade_finisher_lunge, "rehit": -1.0, "speed": 1.0, "blade": true})
		_attack_range = blade_reach
		return
	var def: Dictionary = mgr.call("get_archetype", _arch)
	var dmg := float(_mq("damage_of", [_arch]))
	var cd := float(_mq("cooldown_of", [_arch]))
	var wind := float(_mq("windup_of", [_arch]))
	if bool(mgr.call("is_melee", _arch)):
		_kind = "melee"
		if Combat.COMBO_TIER.has(_arch) and Combat.CHAINS.has(_arch):
			var tier := clampi(int(Combat.COMBO_TIER[_arch]), 0, 3)
			var chain: Array = Combat.CHAINS[_arch]
			var sc := cd / maxf(float(def.get("cooldown", 0.65)), 0.01)
			for i in chain.size():
				var step: Dictionary = chain[i]
				var fin := i == chain.size() - 1
				var s0 := tier_strike_start[tier] * sc
				var win := float(step["window"]) * sc if step.has("window") else (tier_strike_end[tier] - tier_strike_start[tier]) * sc
				_steps.append({"clips": step.get("clip", []), "total": (tier_finisher_recovery[tier] if fin else tier_total[tier]) * sc,
					"s0": s0, "s1": s0 + win, "hb": _hitbox(def, i, step.get("ov", {})), "damage": dmg * (finisher_damage_mult if fin else 1.0),
					"fin": fin, "lunge": float(step.get("lunge", -1.0)), "rehit": float(step.get("rehit", -1.0)), "speed": float(step.get("speed", 1.0))})
		else:
			var clips: Array = ["whip_lash", "melee_downward"] if _arch == "whip" else ["melee_horizontal", "sword_regular_a"]
			_steps.append({"clips": clips, "total": maxf(cd, 0.3), "s0": wind, "s1": wind + 0.14, "hb": _hitbox(def, 0, {}),
				"damage": dmg, "fin": true, "lunge": -1.0, "rehit": -1.0, "speed": 1.0})
		_attack_range = 1.6
		for st: Dictionary in _steps:
			_attack_range = maxf(_attack_range, _hb_reach(st["hb"]))
		return
	var lob := def.has("radius")
	_kind = "lob" if lob else "ranged"
	var clips2: Array = ["overhand_throw"]
	if _arch == "pistol":
		clips2 = ["pistol_shoot"]
	elif _arch in BULLET_GUNS or _arch == "grenade_launcher" or _arch == "bow":
		clips2 = ["rifle_fire", "pistol_shoot"]
	_shot = {"cooldown": maxf(cd, 0.08), "windup": maxf(wind, ranged_min_windup), "damage": dmg,
		"speed": clampf(float(_mq("projectile_speed_of", [_arch])), 10.0, maxf(projectile_speed_cap, 10.0)),
		"range": float(def.get("range", 14.0)), "clips": clips2, "orb": false, "gun": _arch in BULLET_GUNS,
		"auto": bool(mgr.call("is_auto", _arch))}
	if lob:
		_shot["radius"] = minf(float(_mq("radius_of", [_arch])), lob_max_radius)
		_shot["fuse"] = minf(float(_mq("fuse_of", [_arch])), lob_max_fuse)
	_attack_range = minf(ranged_keep_distance, float(_shot["range"]) * 0.8)

## hitbox_of's dictionary for chain hit `i`, with the chain's own override applied (same keys resolve_melee reads).
func _hitbox(def: Dictionary, i: int, ov: Dictionary) -> Dictionary:
	var hb: Dictionary = _mq("hitbox_of", [_arch, i])
	var k := float(mgr.get("weapon_reach_multiplier"))
	match str(ov.get("hitbox", "")):
		"arc":
			hb = {"shape": "arc", "reach": float(ov.get("reach", def.get("reach", 2.2))) * k, "half_angle": float(ov.get("half_angle", def.get("half_angle", 70.0)))}
		"thrust":
			hb = {"shape": "lane", "reach": float(ov.get("reach", def.get("reach", 2.6))) * k, "width": float(ov.get("width", def.get("width", 0.9)))}
		"overhead":
			hb = {"shape": "circle", "offset": float(ov.get("reach", def.get("reach", 2.2))) * k,
				"radius": float(ov.get("shock_radius", def.get("shock_radius", 2.4))) * k}
		_:
			hb = hb.duplicate()
			if ov.has("reach"):
				hb["reach"] = float(ov["reach"]) * k
			if ov.has("half_angle"):
				hb["half_angle"] = float(ov["half_angle"])
	return hb

func _hb_reach(hb: Dictionary) -> float:
	if str(hb.get("shape", "arc")) == "circle":
		return float(hb.get("offset", 1.5)) + float(hb.get("radius", 1.5)) * 0.6
	return float(hb.get("reach", 2.0))

# ---------------------------------------------------------------- clips

func _clip(clip_name: String) -> StringName:
	if anim == null or clip_name == "":
		return &""
	if _clips.has(clip_name):
		return _clips[clip_name]
	var out: StringName = &""
	if anim.has_animation(StringName(clip_name)):
		out = StringName(clip_name)
	else:
		for pattern in CLIP_DIRS:
			var path := pattern % clip_name
			if ResourceLoader.exists(path):
				var a := load(path) as Animation
				if a != null:
					if not anim.has_animation_library(&"you"):
						anim.add_animation_library(&"you", AnimationLibrary.new())
					var lib := anim.get_animation_library(&"you")
					if not lib.has_animation(StringName(clip_name)):
						lib.add_animation(StringName(clip_name), a)
					out = StringName("you/" + clip_name)
					break
	_clips[clip_name] = out
	return out

func _first_clip(names: Array) -> StringName:
	for n in names:
		var c := _clip(str(n))
		if c != &"":
			return c
	return &""

func _play(clip: StringName, blend: float = 0.1, speed: float = 1.0) -> float:
	if anim == null or clip == &"" or not anim.has_animation(clip):
		return 0.0
	anim.play(clip, blend, speed)
	return anim.get_animation(clip).length / maxf(speed, 0.05)

func _loop(clip_name: String) -> void:
	if anim != null and anim.has_animation(StringName(clip_name)) and anim.current_animation != clip_name:
		anim.play(StringName(clip_name), _p_blend)

# ---------------------------------------------------------------- bench intro

func _sit() -> void:
	state = St.SIT
	visual.rotation.y = seat_yaw
	if anim != null:
		if anim.has_animation(&"crouch_idle"):
			anim.play(&"crouch_idle")
		elif anim.has_animation(&"idle"):
			anim.play(&"idle")

func is_dormant() -> bool:
	return state == St.SIT or state == St.INTRO

func begin_intro() -> void:
	if state != St.SIT:
		return
	state = St.INTRO
	_intro_t = 0.0
	_set_intro_phase(Intro.STAND)
	intro_started.emit()

func skip_intro() -> void:
	if state != St.INTRO:
		return
	global_position = _stand_position()
	_head_pitch = 0.0
	_reveal_weapon(false)
	_end_intro()

func _stand_position() -> Vector3:
	return seat_position + Basis(Vector3.UP, seat_yaw) * stand_offset

func _set_intro_phase(p: int) -> void:
	intro_phase = p
	match p:
		Intro.STAND:
			_play(&"idle", 0.42)
			var tw := create_tween()
			tw.tween_property(self, "global_position", _stand_position(), clampf(intro_stand_time * 0.75, 0.25, 1.2)) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		Intro.DRAW:
			var c := _first_clip(Array(draw_clip_names))
			if c != &"":
				_play(c, 0.12, anim.get_animation(c).length / maxf(intro_draw_time, 0.2))

func _step_intro(delta: float) -> void:
	_intro_t += delta
	var to := _to_player()
	if to.length_squared() > 0.01:
		_face(to.normalized(), delta)
	var t := _intro_t
	if t < intro_stand_time:
		_head_pitch = 0.0
		return
	t -= intro_stand_time
	if t < intro_look_time:
		if intro_phase != Intro.LOOK:
			_set_intro_phase(Intro.LOOK)
		# up to your face, slowly down to your boots, back up to meet your eyes
		var u := t / maxf(intro_look_time, 0.01)
		var up := -deg_to_rad(intro_look_up_degrees)
		var down := deg_to_rad(intro_look_down_degrees)
		if u < 0.22:
			_head_pitch = lerpf(0.0, up, smoothstep(0.0, 0.22, u))
		elif u < 0.68:
			_head_pitch = lerpf(up, down, smoothstep(0.22, 0.68, u))
		else:
			_head_pitch = lerpf(down, 0.0, smoothstep(0.68, 1.0, u))
		return
	t -= intro_look_time
	if t < intro_nod_time:
		if intro_phase != Intro.NOD:
			_set_intro_phase(Intro.NOD)
		var u2 := t / maxf(intro_nod_time, 0.01)
		_head_pitch = deg_to_rad(intro_nod_degrees) * pow(sin(u2 * TAU), 2.0) * (1.0 - u2 * 0.35)
		return
	t -= intro_nod_time
	_head_pitch = 0.0
	if t < intro_draw_time:
		if intro_phase != Intro.DRAW:
			_set_intro_phase(Intro.DRAW)
		if not _drawn and t >= intro_draw_time * intro_draw_reveal:
			_reveal_weapon(true)
		return
	if not _drawn:
		_reveal_weapon(false)
	_end_intro()

func _reveal_weapon(flash: bool) -> void:
	_drawn = true
	if mount != null:
		mount.visible = true
	if flash and _hit_light != null:
		_hit_light.light_color = _weapon_color
		_hit_light.light_energy = 3.2
		create_tween().tween_property(_hit_light, "light_energy", 0.0, 0.45)

func _end_intro() -> void:
	intro_phase = Intro.DONE
	state = St.FIGHT
	_busy_until = _t + 0.35
	intro_finished.emit()

## The look up and down and the nod ride on top of whatever clip is playing: the head bone is pitched around the model's
## side axis right after the AnimationPlayer has written its pose.
func _on_mixer_applied() -> void:
	if skeleton == null or _head_bone < 0 or absf(_head_pitch) < 0.0005:
		return
	var parent := skeleton.get_bone_parent(_head_bone)
	var parent_basis := skeleton.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
	var head_basis := skeleton.get_bone_global_pose(_head_bone).basis.orthonormalized()
	var pitched := Basis(Vector3.RIGHT, _head_pitch) * head_basis
	skeleton.set_bone_pose_rotation(_head_bone, (parent_basis.inverse() * pitched).get_rotation_quaternion())

# ---------------------------------------------------------------- frame

func _physics_process(delta: float) -> void:
	_t += delta
	match state:
		St.SIT:
			return
		St.INTRO:
			_step_intro(delta)
			return
		St.DEAD:
			velocity.x = move_toward(velocity.x, 0.0, _p_decel * delta)
			velocity.z = move_toward(velocity.z, 0.0, _p_decel * delta)
			_fall(delta)
			move_and_slide()
			return
	_step_projectiles(delta)
	_step_lobs(delta)
	if player == null or not is_instance_valid(player) or PlayerHealthRef.is_dead:
		_move(Vector3.ZERO, delta)
		_loop("idle")
		return
	if _sd_t >= 0.0:
		_step_self_destruct(delta)
	elif _rolling:
		_step_roll(delta)
	elif not _atk.is_empty():
		_step_attack(delta)
	elif not _pending_shots.is_empty() or _t < _busy_until:
		_step_pending_shots()
		_move(Vector3.ZERO, delta)
	else:
		if not _maybe_start_self_destruct():
			_think(delta)
	_keep_apart()
	_fall(delta)
	move_and_slide()

const PlayerHealthRef := preload("res://scripts/player_health.gd")

# ---------------------------------------------------------------- self-destruct (below self_destruct_hp_fraction)

func _maybe_start_self_destruct() -> bool:
	if not self_destruct_enabled or hp > max_hp * self_destruct_hp_fraction:
		return false
	if _sd_next < 0.0:
		_sd_next = _t + self_destruct_first_delay
	if _t < _sd_next:
		return false
	_sd_t = 0.0
	velocity.x = 0.0
	velocity.z = 0.0
	_play(&"idle", 0.2)
	self_destruct_started.emit(self_destruct_windup)
	return true

func _step_self_destruct(delta: float) -> void:
	_sd_t += delta
	_move(Vector3.ZERO, delta)
	var to := _to_player()
	if to.length_squared() > 0.01:
		_face(to.normalized(), delta)
	var k := clampf(_sd_t / maxf(self_destruct_windup, 0.1), 0.0, 1.0)
	# He swells, glows and flickers faster and faster.
	visual.scale = Vector3.ONE * (1.0 + 0.16 * k + 0.03 * sin(_sd_t * (10.0 + 30.0 * k)))
	if _hit_light != null:
		_hit_light.light_color = Color(1.0, 0.25 + 0.5 * k, 0.1)
		_hit_light.light_energy = self_destruct_light_energy * k * (0.6 + 0.4 * absf(sin(_sd_t * (6.0 + 24.0 * k))))
	if _sd_t >= self_destruct_windup:
		_fire_self_destruct()

func _fire_self_destruct() -> void:
	_sd_t = -1.0
	_sd_next = _t + self_destruct_interval
	_busy_until = _t + 0.9
	visual.scale = Vector3.ONE
	if _hit_light != null:
		_hit_light.light_color = Color(1.0, 0.7, 0.35)
		_hit_light.light_energy = self_destruct_light_energy * 2.5
		create_tween().tween_property(_hit_light, "light_energy", 0.0, 0.7)
	_spawn_blast_ring()
	self_destruct_fired.emit()
	if player != null and is_instance_valid(player) and not PlayerHealthRef.is_dead:
		hit_player.emit(self, self_destruct_damage / maxf(PlayerHealthRef.max_health, 1.0)) # anywhere on the map

func _spawn_blast_ring() -> void:
	if _sd_ring != null and is_instance_valid(_sd_ring):
		_sd_ring.queue_free()
	_sd_ring = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	_sd_ring.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(1.0, 0.55, 0.2, 0.55)
	_sd_ring.material_override = mat
	_sd_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sd_ring)
	_sd_ring.position = Vector3(0.0, 1.0, 0.0)
	var ring := _sd_ring
	var tw := create_tween().set_parallel(true)
	tw.tween_property(ring, "scale", Vector3.ONE * 60.0, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.7)
	tw.chain().tween_callback(ring.queue_free)

func _fall(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = 0.0

func _to_player() -> Vector3:
	var to := player.global_position - global_position
	to.y = 0.0
	return to

func _facing() -> Vector3:
	var f := visual.global_transform.basis.z
	f.y = 0.0
	return f.normalized() if f.length_squared() > 0.0001 else Vector3(0.0, 0.0, 1.0)

func _face(dir: Vector3, delta: float, snap: bool = false) -> void:
	var yaw := atan2(dir.x, dir.z)
	visual.rotation.y = yaw if snap else lerp_angle(visual.rotation.y, yaw, clampf(_p_turn * delta, 0.0, 1.0))

func _move(dir: Vector3, delta: float, speed_scale: float = 1.0) -> void:
	var target := dir * _p_speed * speed_scale
	var rate := _p_accel if dir.length_squared() > 0.001 else _p_decel
	velocity.x = move_toward(velocity.x, target.x, rate * delta)
	velocity.z = move_toward(velocity.z, target.z, rate * delta)

func _inside(p: Vector3, margin: float = 0.6) -> bool:
	return p.x > arena_x.x + margin and p.x < arena_x.y - margin and p.z > arena_z.x + margin and p.z < arena_z.y - margin

## Two bodies, no shared collision layer: a soft push keeps him from standing inside the player.
func _keep_apart() -> void:
	if _rolling:
		return
	var to := _to_player()
	var d := to.length()
	if d < 0.8 and d > 0.001:
		var push := -to / d * (0.8 - d) * 14.0
		velocity.x += push.x
		velocity.z += push.z

# ---------------------------------------------------------------- brain

func _think(delta: float) -> void:
	var to := _to_player()
	var dist := to.length()
	var dir := to / dist if dist > 0.001 else _facing()
	if _wants_dodge(dist):
		_start_roll(_dodge_dir(dir))
		return
	if _kind == "blade" or _kind == "melee":
		_face(dir, delta)
		if dist > _attack_range * 0.85:
			_move(dir, delta)
			_loop("sprint_loop")
		else:
			_start_melee(dir, dist)
		return
	# ranged / lobbed / staff: hold the range, circle, shoot
	_face(dir, delta)
	if _t >= _strafe_until:
		_strafe_until = _t + strafe_switch_time * randf_range(0.7, 1.3)
		_strafe = -_strafe if randf() < 0.6 else _strafe
	var side := Vector3(dir.z, 0.0, -dir.x) * _strafe
	var want := side
	if dist < ranged_min_distance:
		want = (side * 0.5 - dir).normalized()
	elif dist > _attack_range * 1.25:
		want = (side * 0.35 + dir).normalized()
	if not _inside(global_position + want * 1.2):
		_strafe = -_strafe
		want = dir if dist > ranged_min_distance else Vector3(dir.z, 0.0, -dir.x) * _strafe
		if not _inside(global_position + want * 1.2):
			want = Vector3.ZERO
	_move(want, delta, 0.8)
	_loop("sprint_loop" if want != Vector3.ZERO else "idle")
	if dist <= float(_shot.get("range", 14.0)):
		_start_shot(dir)

## The player's own answer to an incoming swing: roll. Looked at once per player attack.
func _wants_dodge(dist: float) -> bool:
	if _t < _next_roll or player == null:
		return false
	var until := int(_pget("action_clip_until_msec", 0))
	if until <= Time.get_ticks_msec() or until == _seen_player_attack or bool(_pget("is_rolling", false)):
		return false
	_seen_player_attack = until
	return dist <= dodge_trigger_range and randf() < dodge_chance

func _dodge_dir(to_player: Vector3) -> Vector3:
	var side := Vector3(to_player.z, 0.0, -to_player.x) * (1.0 if randf() < 0.5 else -1.0)
	var reach := _p_roll_speed * _p_roll_duration
	for cand: Vector3 in [(side - to_player * 0.4).normalized(), (-side - to_player * 0.4).normalized(), -to_player, side, -side]:
		if _inside(global_position + cand * reach, 0.3):
			return cand
	return side

# ---------------------------------------------------------------- dodge roll (the player's numbers and clip)

func _start_roll(dir: Vector3) -> void:
	_rolling = true
	_roll_dir = dir
	_roll_end = _t + _p_roll_duration
	_next_roll = _roll_end + maxf(roll_min_interval, _p_roll_cooldown)
	_invuln_until = _t + float(_p_roll_iframes) / 60.0
	_atk = {}
	_pending_shots.clear()
	_face(dir, 0.0, true)
	if _roll_clip != &"" and anim != null:
		var clip := anim.get_animation(_roll_clip)
		var roll_part := float(clip.get_meta("roll_end", clip.length))
		anim.play(_roll_clip, _p_roll_blend, roll_part / maxf(_p_roll_duration, 0.05))
		anim.seek(0.0, true)
	elif anim != null and anim.has_animation(&"roll"):
		anim.play(&"roll", _p_roll_blend, anim.get_animation(&"roll").length / maxf(_p_roll_duration, 0.05))

func _step_roll(_delta: float) -> void:
	velocity.x = _roll_dir.x * _p_roll_speed
	velocity.z = _roll_dir.z * _p_roll_speed
	if _t >= _roll_end:
		_rolling = false
		_busy_until = _t + 0.12
		_chain_i = 0

# ---------------------------------------------------------------- melee

func _start_melee(dir: Vector3, dist: float) -> void:
	if _steps.is_empty():
		return
	if _t - _chain_end > chain_reset_idle:
		_chain_i = 0
	var idx := _chain_i % _steps.size()
	var step: Dictionary = _steps[idx]
	_face(dir, 0.0, true)
	_side = -_side
	var total := float(step["total"])
	var s1 := float(step["s1"])
	var clip := _first_clip(step["clips"])
	if clip != &"":
		var target_len := maxf(s1 + (total - s1) * clip_end_in_recovery, 0.2)
		_play(clip, 0.05, clampf(anim.get_animation(clip).length / target_len, 0.5, 3.5) * float(step["speed"]))
	# step in, as the player's swing lunges him forward
	var lunge := float(step["lunge"])
	if lunge < 0.0:
		lunge = 0.8
	var gap := dist - 0.95
	if lunge > 0.0 and gap > 0.0:
		_lunge = dir * minf(gap, lunge) / 0.18
		_lunge_until = _t + 0.18
	_atk = {"step": step, "t0": _t, "hit": false, "rehit_done": false, "dir": dir}
	var origin := global_position + Vector3(0.0, 1.0, 0.0)
	if bool(step.get("blade", false)):
		slash_arc.emit(origin, dir, _side)
	elif car != null and bool(mgr.get("show_swing_trails")):
		Fx.fx_swing(car, origin, dir, step["hb"], _weapon_color, 0.0, _side, clampf(float(step["s0"]) + 0.16, 0.14, 0.6), _arch == "whip")

func _step_attack(delta: float) -> void:
	var step: Dictionary = _atk["step"]
	var rel := _t - float(_atk["t0"])
	if _t < _lunge_until:
		velocity.x = _lunge.x
		velocity.z = _lunge.z
	else:
		_move(Vector3.ZERO, delta)
	if rel >= float(step["s0"]) and rel <= float(step["s1"]) and not bool(_atk["hit"]):
		if _player_in(step["hb"], _atk["dir"]):
			_atk["hit"] = true
			hit_player.emit(self, float(step["damage"]) * damage_fraction_per_point)
	var rehit := float(step["rehit"])
	if rehit >= 0.0 and not bool(_atk["rehit_done"]) and rel >= lerpf(float(step["s0"]), float(step["s1"]), rehit):
		_atk["rehit_done"] = true
		_atk["hit"] = false
	if rel < float(step["total"]):
		return
	var fin := bool(step["fin"])
	_atk = {}
	_chain_end = _t
	if fin:
		_chain_i = 0
		_busy_until = _t + post_combo_pause
		_loop("idle")
		return
	_chain_i += 1
	# keep the chain going only while the player is still in front of the weapon, as a player would
	if _to_player().length() > _attack_range * chain_reach_slack:
		_busy_until = _t + randf_range(attack_pause_min, attack_pause_max)

func _player_in(hb: Dictionary, dir: Vector3) -> bool:
	var to := player.global_position - global_position
	if absf(to.y) > 1.8:
		return false
	to.y = 0.0
	var dist := to.length()
	match str(hb.get("shape", "arc")):
		"lane":
			var along := to.dot(dir)
			var across := absf(to.dot(Vector3(dir.z, 0.0, -dir.x)))
			return along >= -0.2 and along <= float(hb.get("reach", 2.4)) + 0.35 and across <= float(hb.get("width", 0.9)) * 0.5 + 0.35
		"circle":
			return (to - dir * float(hb.get("offset", 1.5))).length() <= float(hb.get("radius", 1.5)) + 0.3
	if dist - 0.35 > float(hb.get("reach", 2.2)):
		return false
	var half := float(hb.get("half_angle", 70.0))
	return dist < 0.9 or half >= 179.0 or to.normalized().dot(dir) >= cos(deg_to_rad(half))

# ---------------------------------------------------------------- shots: guns, bow, thrown weapons, grenades, spells

func _start_shot(dir: Vector3) -> void:
	if _burst_left <= 0:
		_burst_left = maxi(ranged_burst_size * (3 if bool(_shot.get("auto", false)) else 1), 1)
	var wind := float(_shot["windup"])
	if bool(_shot.get("auto", false)) and _burst_left < ranged_burst_size * 3:
		wind = 0.0 # held trigger: only the first round of a burst is aimed
	var clip := _first_clip(_shot["clips"])
	if clip != &"" and wind > 0.0:
		_play(clip, 0.06, clampf(anim.get_animation(clip).length / maxf(wind + float(_shot["cooldown"]) * 0.8, 0.25), 0.6, 3.0))
	_pending_shots.append({"at": _t + wind})
	_busy_until = _t + wind + float(_shot["cooldown"])
	_burst_left -= 1
	if _burst_left <= 0:
		_busy_until += ranged_reload_pause # magazine / quiver / breath: the opening
	_face(dir, 0.0, true)

func _step_pending_shots() -> void:
	if _pending_shots.is_empty():
		return
	var to := _to_player()
	if to.length_squared() > 0.01:
		_face(to.normalized(), 0.0, true)
	if _t < float((_pending_shots[0] as Dictionary)["at"]):
		return
	_pending_shots.pop_front()
	_fire()

func _fire() -> void:
	var dir := _facing()
	var muzzle := global_position + Vector3(0.0, 1.25, 0.0) + dir * 0.55
	var aim := (player.global_position + Vector3(0.0, 0.95, 0.0) - muzzle).normalized()
	if _kind == "lob":
		_throw_lob(muzzle)
		return
	if _arch == "shotgun":
		var n := maxi(shotgun_pellets, 1)
		for i in n:
			var ang := deg_to_rad(shotgun_spread_degrees) * (float(i) / float(maxi(n - 1, 1)) - 0.5) * 2.0
			_spawn_projectile(muzzle, aim.rotated(Vector3.UP, ang), float(_shot["damage"]) / float(n) * 1.6)
		return
	_spawn_projectile(muzzle, aim, float(_shot["damage"]))

func _glow_mat(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(col.r * energy, col.g * energy, col.b * energy)
	return m

func _trail(col: Color, amount: int, scale_px: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = 0.35
	p.local_coords = false
	p.direction = Vector3.ZERO
	p.spread = 180.0
	p.initial_velocity_min = 0.1
	p.initial_velocity_max = 0.6
	p.gravity = Vector3.ZERO
	p.scale_amount_min = scale_px * 0.5
	p.scale_amount_max = scale_px
	var q := QuadMesh.new()
	q.size = Vector2(0.1, 0.1)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(col.r, col.g, col.b, 0.8)
	q.material = m
	p.mesh = q
	return p

func _spawn_projectile(from: Vector3, dir: Vector3, damage: float) -> void:
	if car == null:
		return
	var node := Node3D.new()
	car.add_child(node)
	node.global_position = from
	node.look_at(from + dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT)
	var spin := 0.0
	if bool(_shot.get("orb", false)):
		var orb := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.16
		sm.height = 0.32
		sm.material = _glow_mat(_weapon_color, 2.6)
		orb.mesh = sm
		node.add_child(orb)
		var halo := MeshInstance3D.new()
		var hm := SphereMesh.new()
		hm.radius = 0.3
		hm.height = 0.6
		var hmat := _glow_mat(_weapon_color, 1.0)
		hmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		hmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		hmat.albedo_color.a = 0.35
		hm.material = hmat
		halo.mesh = hm
		node.add_child(halo)
		node.add_child(_trail(_weapon_color, 22, 1.6))
	elif bool(_shot.get("gun", false)):
		var tracer := MeshInstance3D.new()
		var cm := CapsuleMesh.new()
		cm.radius = 0.035
		cm.height = 0.9
		cm.material = _glow_mat(Color(1.0, 0.82, 0.45), 2.4)
		tracer.mesh = cm
		tracer.rotation.x = PI * 0.5
		node.add_child(tracer)
	else:
		# bow arrows and thrown weapons fly as the weapon itself
		var model: Node3D = _mq("build_model", [_arch])
		if model != null:
			model.scale = Vector3.ONE * 0.55
			model.rotation.x = -PI * 0.5
			node.add_child(model)
		node.add_child(_trail(_weapon_color, 12, 1.0))
		spin = 0.0 if _arch in ["bow", "javelin", "pilum", "harpoon", "dart", "kunai", "throwing_knife"] else 14.0
	var light := OmniLight3D.new()
	light.light_color = _weapon_color if not bool(_shot.get("gun", false)) else Color(1.0, 0.8, 0.45)
	light.light_energy = 1.1
	light.omni_range = 2.4
	node.add_child(light)
	var speed := float(_shot["speed"])
	_projectiles.append({"node": node, "vel": dir * speed, "life": float(_shot["range"]) / maxf(speed, 1.0), "damage": damage, "spin": spin})

func _step_projectiles(delta: float) -> void:
	var i := 0
	while i < _projectiles.size():
		var p: Dictionary = _projectiles[i]
		var node := p["node"] as Node3D
		var gone := node == null or not is_instance_valid(node)
		if not gone:
			var step: Vector3 = (p["vel"] as Vector3) * delta
			var a := node.global_position
			node.global_position = a + step
			if float(p["spin"]) != 0.0:
				node.rotate_object_local(Vector3.RIGHT, float(p["spin"]) * delta)
			p["life"] = float(p["life"]) - delta
			if player != null and is_instance_valid(player):
				# closest point of this frame's travel to the player's chest
				var c := player.global_position + Vector3(0.0, 0.95, 0.0)
				var seg_len := step.length()
				var u := clampf((c - a).dot(step) / maxf(seg_len * seg_len, 0.0001), 0.0, 1.0)
				if (a + step * u).distance_to(c) <= projectile_hit_radius:
					hit_player.emit(self, float(p["damage"]) * damage_fraction_per_point)
					gone = true
			if float(p["life"]) <= 0.0 or node.global_position.y < -1.0:
				gone = true
			if gone:
				node.queue_free()
		if gone:
			_projectiles.remove_at(i)
		else:
			i += 1

func _throw_lob(from: Vector3) -> void:
	if car == null:
		return
	var node := Node3D.new()
	car.add_child(node)
	node.global_position = from
	var model: Node3D = _mq("build_model", [_arch])
	if model != null:
		model.scale = Vector3.ONE * 0.6
		node.add_child(model)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.4, 0.15)
	light.light_energy = 1.4
	light.omni_range = 2.6
	node.add_child(light)
	var land := player.global_position
	land.y = global_position.y + 0.12
	_lobs.append({"node": node, "from": from, "to": land, "t": 0.0, "fuse": float(_shot.get("fuse", 1.0)), "light": light,
		"radius": float(_shot.get("radius", 3.0)), "damage": float(_shot["damage"]), "ring": null})

func _step_lobs(delta: float) -> void:
	var i := 0
	while i < _lobs.size():
		var l: Dictionary = _lobs[i]
		var node := l["node"] as Node3D
		if node == null or not is_instance_valid(node):
			_lobs.remove_at(i)
			continue
		l["t"] = float(l["t"]) + delta
		var t := float(l["t"])
		var flight := maxf(lob_flight_time, 0.1)
		if t < flight:
			var u := t / flight
			var pos := (l["from"] as Vector3).lerp(l["to"], u)
			pos.y += sin(u * PI) * 2.4
			node.global_position = pos
			node.rotate_object_local(Vector3.RIGHT, 9.0 * delta)
		else:
			var fuse := maxf(float(l["fuse"]), 0.05)
			var f := (t - flight) / fuse
			if l["ring"] == null:
				node.global_position = l["to"]
				l["ring"] = _blast_ring(l["to"], float(l["radius"]))
			# the fuse is read off the bomb itself: its light flickers faster and faster, the ring closes in
			(l["light"] as OmniLight3D).light_energy = 1.0 + 2.5 * absf(sin(f * f * 30.0))
			var ring := l["ring"] as MeshInstance3D
			if ring != null and is_instance_valid(ring):
				ring.scale = Vector3.ONE * lerpf(1.0, 0.25, clampf(f, 0.0, 1.0))
			if f >= 1.0:
				_explode(l["to"], float(l["radius"]), float(l["damage"]))
				if ring != null and is_instance_valid(ring):
					ring.queue_free()
				node.queue_free()
				_lobs.remove_at(i)
				continue
		i += 1

func _blast_ring(at: Vector3, radius: float) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = radius - 0.05
	tm.outer_radius = radius
	tm.rings = 48
	tm.ring_segments = 6
	var m := _glow_mat(Color(1.0, 0.3, 0.1), 1.8)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color.a = 0.7
	tm.material = m
	ring.mesh = tm
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	car.add_child(ring)
	ring.global_position = at + Vector3(0.0, 0.03, 0.0)
	return ring

func _explode(at: Vector3, radius: float, damage: float) -> void:
	var fx := Node3D.new()
	car.add_child(fx)
	fx.global_position = at
	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.55, 0.2)
	flash.light_energy = 7.0
	flash.omni_range = radius * 2.2
	flash.position.y = 0.6
	fx.add_child(flash)
	var burst := _trail(Color(1.0, 0.5, 0.15), 70, 4.0)
	burst.one_shot = true
	burst.explosiveness = 0.95
	burst.lifetime = 0.55
	burst.initial_velocity_min = radius * 1.4
	burst.initial_velocity_max = radius * 3.2
	burst.direction = Vector3.UP
	burst.spread = 85.0
	burst.gravity = Vector3(0.0, -6.0, 0.0)
	burst.position.y = 0.2
	fx.add_child(burst)
	burst.emitting = true
	var tw := fx.create_tween()
	tw.tween_property(flash, "light_energy", 0.0, 0.4)
	tw.tween_interval(0.5)
	tw.tween_callback(fx.queue_free)
	if player != null and is_instance_valid(player):
		var d := player.global_position - at
		if absf(d.y) < 2.0 and Vector2(d.x, d.z).length() <= radius:
			hit_player.emit(self, damage * damage_fraction_per_point)

# ---------------------------------------------------------------- being hit

func get_hit_center() -> Vector3:
	return global_position + Vector3(0.0, 1.0, 0.0)

func take_hit(damage: float) -> void:
	if not alive:
		return
	if is_dormant():
		provoked.emit() # shot from across the platform: he gets up
		return
	if _t < _invuln_until:
		return # mid-roll, the same i-frames the player's roll gives
	hp = maxf(hp - damage, 0.0)
	hp_changed.emit(hp, max_hp)
	if _hit_light != null:
		_hit_light.light_color = Color(1.0, 0.95, 0.9)
		_hit_light.light_energy = 2.4
		create_tween().tween_property(_hit_light, "light_energy", 0.0, 0.18)
	if hp <= 0.0:
		_die()
		return
	if _atk.is_empty() and not _rolling and _pending_shots.is_empty():
		_busy_until = maxf(_busy_until, _t + hit_stagger_time)
		_play(&"hit_chest", 0.04, 1.4)

func _die() -> void:
	alive = false
	state = St.DEAD
	_sd_t = -1.0
	if visual != null:
		visual.scale = Vector3.ONE
	_atk = {}
	_pending_shots.clear()
	_rolling = false
	for p: Dictionary in _projectiles:
		if is_instance_valid(p["node"]):
			(p["node"] as Node).queue_free()
	_projectiles.clear()
	for l: Dictionary in _lobs:
		if l["ring"] != null and is_instance_valid(l["ring"]):
			(l["ring"] as Node).queue_free()
		if is_instance_valid(l["node"]):
			(l["node"] as Node).queue_free()
	_lobs.clear()
	remove_from_group("blade_target")
	if anim != null and anim.has_animation(&"death"):
		anim.get_animation(&"death").loop_mode = Animation.LOOP_NONE
		anim.play(&"death", 0.1)
	defeated.emit(self)
