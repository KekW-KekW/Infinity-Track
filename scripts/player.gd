extends CharacterBody3D

const CharacterRoster := preload("res://scripts/character_roster.gd")
const PlayerInventoryUIScript := preload("res://scripts/player_inventory_ui.gd")

const PlayerOvercharge := preload("res://scripts/player_overcharge.gd")
const PlayerHealth := preload("res://scripts/player_health.gd")
const CheatState := preload("res://scripts/cheats.gd")
const BladeGripFix := preload("res://scripts/blade_grip_fix.gd")
const WeaponDropsScript := preload("res://scripts/weapon_drops.gd") # archetype weapon items (built in code)
const ItemRarityScript := preload("res://scripts/item_rarity.gd")
const HoldPosesScript := preload("res://scripts/weapon_hold_poses.gd")
const ClassGear := preload("res://scripts/class_gear.gd") # sculpted class outfits + body repaint (Dec 20)
const SpellSystemScript := preload("res://scripts/spell_system.gd") # staves, scrolls, orbs (Staff & Scroll spells)

const INVENTORY_META_KEY :="infinity_train_inventory_state"
const CONTROL_SCHEME_META_KEY := "infinity_train_control_scheme" # "wasd" (default) or "click"
const CLICK_ARRIVE_DIST := 0.3
const CLICK_MODE_START_PITCH_DEG := -40.0
const CLICK_MODE_MAX_START_PITCH_DEG := -20.0
## Direction each slash clip really swings in (measured from the blade tip): -1 = right to left, 1 = left to right.
const SLASH_CLIP_DIRECTIONS := {
	&"sword_regular_a": -1.0,
	&"sword_regular_b": 1.0,
	&"sword_regular_c": -1.0,
	&"sword_attack": -1.0,
}
const DEFAULT_WEAPON_MODELS := {
	"laser_light_blade": "res://assets/weapons/laser_light_blade.glb",
}

@export var move_speed: float = 6.5
@export var acceleration: float = 16.0
@export var turn_speed: float = 12.0
@export var mouse_sensitivity: float = 0.003
@export var min_pitch_deg: float = -65.0
@export var max_pitch_deg: float = 25.0
@export var anim_blend_time: float = 0.15
@export_group("Movement Smoothness (land)")
## Ground acceleration toward the input direction, m/s^2 (swimming keeps using `acceleration`, set by ocean_swim.gd).
@export var move_accel: float = 22.0
## Ground deceleration when input is released or reduced, m/s^2 (higher = crisper stop).
@export var move_decel: float = 30.0
## How quickly the model turns toward the move direction (per second; frame-rate independent).
@export var turn_smoothness: float = 12.0
## Seconds a Roll press is remembered while on cooldown / mid-action, then fires as soon as it's allowed.
@export var input_buffer_window: float = 0.18
## 0 = walk/run animation at a fixed speed; 1 = playback follows actual movement speed (ramps up/down smoothly).
@export_range(0.0, 1.0) var anim_speed_scale_strength: float = 0.8
## Forward lean (degrees) of the body at full run speed on land. 0 = off.
@export var run_lean_degrees: float = 5.0
@export_group("Jump (enabled per level)")
@export var jump_enabled: bool = false
@export var jump_velocity: float = 5.6

@export_group("Click-to-Move Assist")
## While click-moving, jump automatically over damaging floor (lava, chill drifts) when there is a safe spot to land. Needs jump_enabled.
@export var click_auto_jump: bool = true
## Takeoff distance (m): the player jumps when damaging floor is this close ahead on the click path.
@export var hazard_jump_lead: float = 1.0
## Fraction of the computed jump distance used when checking the landing spot (lower = more cautious).
@export_range(0.3, 1.0, 0.05) var hazard_landing_factor: float = 0.85
## If damaging floor is ahead and no safe landing exists, stop at the edge instead of walking in.
@export var hazard_stop_when_unsafe: bool = true
## While click-moving, swing the blade automatically at enemies this close (m).
@export var click_auto_attack: bool = true
@export var auto_attack_radius: float = 2.4
## Script file names of blade targets that are NOT auto-attacked (breakables / disguised chests / spores).
@export var auto_attack_ignore_scripts: PackedStringArray = ["mystery_box.gd", "treasure_mimic.gd", "jungle_spore.gd", "tutorial_target.gd"]

@export_group("Roll (dodge)")
@export var roll_enabled: bool = true
## Default Q (Ctrl is "descend" while swimming, Shift sprints, E interacts, I inventory).
@export var roll_key: Key = KEY_Q
## Burst speed during a roll, m/s.
@export var roll_speed: float = 11.0
@export var roll_duration: float = 0.4
## OVER CHARGE spent per roll.
@export var roll_stamina_cost: float = 7.5
## Multiplier on the roll cost (2.5 = rolling costs 2.5x the base roll_stamina_cost).
@export var roll_stamina_cost_multiplier: float = 2.5
## Damage immunity at the start of a roll (the "i-frame" window), in physics frames (60 per second), the same at any fps.
@export var roll_i_frames: int = 13
@export var roll_cooldown: float = 0.35
## false: a roll can't start below roll_stamina_cost (the OVER CHARGE bar flashes red instead).
## true: a shorter, weaker recovery roll is allowed; it drains OVER CHARGE to 0 (exhausted: no sprint/boost).
@export var allow_low_stamina_roll: bool = false
## Height of the body centre above the feet; the roll flip pivots around it so the model doesn't clip into the floor.
@export var roll_body_center_height: float = 0.9
## Land roll animation (Mixamo, built by scripts/tools/build_nomad_roll.gd). When it is missing, the old flip is used.
@export var roll_anim_path: String = "res://animations/mixamo/space_nomad/nomad_roll.res"
## Seconds to blend from walking/standing into the roll animation (small = snappy start).
@export var roll_anim_blend_in: float = 0.06
## Seconds to blend from the roll's get-up back into walking/standing, so it flows instead of snapping.
@export var roll_anim_blend_out: float = 0.28

@export_group("Equipped Weapon & Inventory")
@export var weapon_hand_offset: Vector3 = Vector3(0.012, 0.036, 0.012):
	set(value):
		weapon_hand_offset = value
		_apply_weapon_mount_transform()
@export var weapon_hand_rotation_degrees: Vector3 = Vector3(0.0, 20.0, -100.0):
	set(value):
		weapon_hand_rotation_degrees = value
		_apply_weapon_mount_transform()
@export var weapon_hand_scale: float = 0.40:
	set(value):
		weapon_hand_scale = value
		_apply_weapon_mount_transform()
@export var inventory_toggle_key: String = "Tab"
## Key that swaps the held weapon with the offhand item (grenades for now).
@export var offhand_swap_key: String = "G"
## Mouse wheel (either direction) also toggles the G item in / out of hand, same as the G key.
@export var offhand_wheel_toggle: bool = true
## Size of archetype weapons (weapon_drops.gd items) in the hand, on top of weapon_hand_scale.
@export var archetype_weapon_scale: float = 1.4
## Size of a held spell staff inside the hand mount (staff_models.gd builds it in metres; 2.5 x the 0.40 mount = life size).
@export var staff_hand_scale: float = 2.5
## Where the hand grips a spell staff, along the staff (metres before the scale; + = hold it lower down).
@export var staff_grip_shift: float = 0.0
## Spell orbs circle this far above Space Nomad's head bone (just over the crowned totem).
@export var spell_orbit_height: float = 0.62

@export_group("Laser Light Blade Direction")
## Degrees the slash arc tilts, and the blade's glowing edge turns, toward the side being slashed (left slash = left, right = right).
@export_range(0.0, 60.0, 1.0) var blade_directional_light_angle: float = 28.0
## Brightness of the light that sweeps along with a slash (0 = off).
@export_range(0.0, 10.0, 0.1) var blade_sweep_light_energy: float = 3.0

@export_group("Blade Grip Fix")
## The model's built-in slash clips roll the right fist over mid-swing, which points the blade down and back. When on, the
## corrected right forearm/hand keys in blade_grip_fix_dir are swapped into these clips at startup (scripts/blade_grip_fix.gd).
@export var blade_grip_fix_enabled: bool = true
@export var blade_grip_fix_dir: String = "res://animations/blade_grip_fix"
@export var blade_grip_fix_clips: PackedStringArray = ["sword_regular_a", "sword_regular_b", "sword_regular_c", "sword_attack"]

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var anim_player: AnimationPlayer
var idle_anim: StringName = &""
var sprint_anim: StringName = &""
var sit_anim: StringName = &""
var jump_anim: StringName = &""
var action_clip_until_msec: int = 0
var controls_enabled: bool = false
## Dec 26: the hub sets this during the stand-up glide after PLAY, so the inventory (Tab / Esc) works from the very first moment
## even though movement and attacks are still locked.
var early_inventory_ok: bool = false
var is_sitting: bool = false
var click_target: Vector3 = Vector3.ZERO
var has_click_target: bool = false
## One auto-swing per click-move order (holding / re-targeting must not machine-gun the blade).
var _click_auto_attacked: bool = false
var click_stuck_time: float = 0.0
var is_rolling: bool = false
var _roll_end_msec: int = 0
var _roll_ready_msec: int = 0
var _roll_dir: Vector3 = Vector3.ZERO
var _roll_tween: Tween
var _roll_speed_now: float = 0.0
var _roll_in_water: bool = false
var _roll_dur: float = 0.4
var _roll_buffer_until_msec: int = 0
## "nomad/roll" once the Mixamo roll is loaded; empty means the old flip.
var _land_roll_clip: StringName = &""
var _anim_speed_smooth: float = 1.0
var _lean: float = 0.0
var _auto_face_dir: Vector3 = Vector3.ZERO
var _auto_face_until_msec: int = 0

var hand_bone_attachment: BoneAttachment3D
var weapon_grip_mount: Node3D
var _archetype_holds: Node # weapon_hold_poses.gd, made the first time an archetype weapon is equipped
var equipped_weapon_visual: Node3D
## Which way the current slash clip swings the blade: -1 = to the left, 1 = to the right.
var slash_direction: float = -1.0
var _slash_tween: Tween
var equipped_weapon_id: String = ""
var inventory_ui: CanvasLayer
var inventory_open: bool = false
var armor_stats: Dictionary = {} # summed stats of equipped armor, kept up to date by the inventory UI
var spell_system: Node # spell_system.gd: scroll loading, orbs and casting while a staff is held
var _spell_head_skeleton: Skeleton3D
var _spell_head_bone: int = -1

@onready var visual: Node3D = $Visual
@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var player_camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D

func _ready() -> void:
	spring_arm.add_excluded_object(get_rid())
	_setup_animations()
	_setup_character_rim()
	_setup_hand_weapon_mount()
	_setup_inventory_ui()
	_setup_spell_system()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_UNPAUSED:
		PlayerHealth.pause_roll_iframes(what == NOTIFICATION_PAUSED)

func set_controls_enabled(enabled: bool, capture_mouse: bool = true) -> void:
	controls_enabled = enabled
	if not enabled:
		_end_roll()
	if enabled:
		is_sitting = false
		_ensure_loadout_equipped()
		if inventory_open:
			_set_inventory_open(false, false)
		if is_click_to_move() and camera_pivot.rotation.x > deg_to_rad(CLICK_MODE_MAX_START_PITCH_DEG):
			# The default camera sits near floor level looking up, so almost no ground is on screen to click.
			camera_pivot.rotation.x = deg_to_rad(CLICK_MODE_START_PITCH_DEG)
		if capture_mouse:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if is_click_to_move() else Input.MOUSE_MODE_CAPTURED
	else:
		has_click_target = false
		if inventory_open:
			_set_inventory_open(false, false)
		velocity = Vector3.ZERO
		if not is_sitting:
			_play_clip(idle_anim)

## True when the Settings "Click to Move" control scheme is active (default is WASD + Mouse).
func is_click_to_move() -> bool:
	return Engine.has_meta(CONTROL_SCHEME_META_KEY) and str(Engine.get_meta(CONTROL_SCHEME_META_KEY)) == "click"

func _pick_ground_point(screen_pos: Vector2) -> void:
	var origin := player_camera.project_ray_origin(screen_pos)
	var end := origin + player_camera.project_ray_normal(screen_pos) * 200.0
	var query := PhysicsRayQueryParameters3D.create(origin, end)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	# Only walkable surfaces: ignore walls, ceilings and the sides of objects.
	if (hit["normal"] as Vector3).y < 0.6:
		return
	click_target = hit["position"]
	has_click_target = true
	_click_auto_attacked = false
	click_stuck_time = 0.0

func enter_sitting_state(seat_world_pos: Vector3, facing_yaw: float) -> void:
	controls_enabled = false
	is_sitting = true
	has_click_target = false
	_end_roll()
	if inventory_open:
		_set_inventory_open(false, false)
	_set_weapon_visible(false)
	velocity = Vector3.ZERO
	visual.rotation.x = 0.0
	_lean = 0.0
	global_position = seat_world_pos
	visual.rotation.y = facing_yaw
	if anim_player != null:
		var target_sit := sit_anim if sit_anim != &"" else idle_anim
		if target_sit != &"":
			anim_player.play(target_sit, 0.1)

func stand_up_from_bench(stand_world_pos: Vector3, target_facing_yaw: float, transition_duration: float) -> void:
	is_sitting = false
	velocity = Vector3.ZERO
	# Sync starting loadout handed off from Character Select & equip blade into right hand immediately
	_initialize_loadout_from_selection(true)
	if anim_player != null and idle_anim != &"":
		anim_player.play(idle_anim, 0.42)
	var step_time := clampf(transition_duration * 0.6, 0.25, 0.85)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "global_position", stand_world_pos, step_time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(visual, "rotation:y", target_facing_yaw, step_time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _setup_hand_weapon_mount() -> void:
	var skeleton := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	var mount_parent: Node3D = visual

	if skeleton != null:
		var right_hand_bone := _find_right_hand_bone_name(skeleton)
		if right_hand_bone != "":
			hand_bone_attachment = BoneAttachment3D.new()
			hand_bone_attachment.name = "RightHandAttachment"
			skeleton.add_child(hand_bone_attachment)
			hand_bone_attachment.bone_name = right_hand_bone
			mount_parent = hand_bone_attachment

	weapon_grip_mount = Node3D.new()
	weapon_grip_mount.name = "WeaponGripMount"
	weapon_grip_mount.visible = false
	mount_parent.add_child(weapon_grip_mount)
	_apply_weapon_mount_transform()

func _find_right_hand_bone_name(skeleton: Skeleton3D) -> String:
	for b in skeleton.get_bone_count():
		var bn := skeleton.get_bone_name(b)
		var low := bn.to_lower()
		var is_finger := ("thumb" in low or "index" in low or "middle" in low or "ring" in low or "pinky" in low)
		if not is_finger and ("righthand" in low or "hand_r" in low or "hand.r" in low or "r_hand" in low):
			return bn
	return ""

func _apply_weapon_mount_transform() -> void:
	if weapon_grip_mount == null:
		return
	weapon_grip_mount.position = weapon_hand_offset
	weapon_grip_mount.rotation_degrees = weapon_hand_rotation_degrees
	weapon_grip_mount.scale = Vector3.ONE * maxf(weapon_hand_scale, 0.01)

func _resolve_active_character_profile() -> Dictionary:
	if has_meta("character_profile"):
		var meta_prof = get_meta("character_profile")
		if meta_prof is Dictionary and not (meta_prof as Dictionary).is_empty():
			return meta_prof as Dictionary
	var selected := CharacterRoster.get_selected_character()
	if not selected.is_empty():
		return selected
	var all_chars := CharacterRoster.get_characters()
	if all_chars.size() > 0:
		return all_chars[0]
	return {}

func _initialize_loadout_from_selection(force_refresh_from_profile: bool = false) -> void:
	var profile := _resolve_active_character_profile()
	var inv_state: Dictionary = {}
	if not force_refresh_from_profile and Engine.has_meta(INVENTORY_META_KEY):
		var saved = Engine.get_meta(INVENTORY_META_KEY)
		if saved is Dictionary:
			inv_state = (saved as Dictionary).duplicate(true)

	_apply_class_palette(profile)
	if inv_state.is_empty():
		var sw: Dictionary = profile.get("starting_weapon", {})
		if str(sw.get("staff", "")) != "":
			# Wizard class: Fire Staff in hand + a stack of Fire scrolls in the offhand
			var staff: Dictionary = SpellSystemScript.make_staff_item(str(sw["staff"]))
			if not staff.is_empty():
				inv_state = {
					"character_id": str(profile.get("id", "")),
					"character_name": str(profile.get("name", "")),
					"equipped_weapon": staff,
					"items": [],
				}
				var so: Dictionary = profile.get("starting_offhand", {})
				var scroll: Dictionary = SpellSystemScript.make_scroll_item(str(so.get("scroll", "")))
				if not scroll.is_empty():
					# One stack holds scroll_stack_max (3); the rest of the starting scrolls go into the bag as full stacks
					var left := maxi(int(so.get("count", 1)), 1)
					var cap: int = SpellSystemScript.scroll_stack_max
					scroll["count"] = mini(left, cap)
					left -= int(scroll["count"])
					inv_state["offhand"] = scroll
					while left > 0:
						var extra: Dictionary = SpellSystemScript.make_scroll_item(str(so.get("scroll", "")))
						extra["count"] = mini(left, cap)
						left -= int(extra["count"])
						(inv_state["items"] as Array).append(extra)
				for xs: Variant in profile.get("starting_extra_scrolls", []): # other scrolls the staff can fire, as full bag stacks
					var left2 := maxi(int((xs as Dictionary).get("count", 1)), 1)
					while left2 > 0:
						var more: Dictionary = SpellSystemScript.make_scroll_item(str((xs as Dictionary).get("scroll", "")))
						if more.is_empty():
							break
						more["count"] = mini(left2, int(SpellSystemScript.scroll_stack_max))
						left2 -= int(more["count"])
						(inv_state["items"] as Array).append(more)
				Engine.set_meta(INVENTORY_META_KEY, inv_state.duplicate(true))
		elif str(sw.get("archetype", "")) != "":
			# Bow / Zweihander classes: a real archetype weapon item (Bow comes with its full 30 arrows)
			var starter: Dictionary = WeaponDropsScript.make_item(str(sw["archetype"]), str(sw.get("element", "")))
			if not starter.is_empty():
				ItemRarityScript.roll_item(starter, int(sw.get("rarity", 0)))
				starter["rarity"] = int(sw.get("rarity", 0))
				if int(sw.get("count", 0)) > 1: # Dec 22: throwable stack (Speedy starts with full stacks)
					starter["count"] = WeaponDropsScript.scaled_count(str(sw["archetype"]), int(sw["count"]))
				inv_state = {
					"character_id": str(profile.get("id", "")),
					"character_name": str(profile.get("name", "")),
					"equipped_weapon": starter,
					"items": [],
				}
				Engine.set_meta(INVENTORY_META_KEY, inv_state.duplicate(true))
		# Dec 21: extra starting items (e.g. Cleaver) go into the bag, built like the starting weapon
		if not inv_state.is_empty():
			for si: Variant in profile.get("starting_items", []):
				var extra: Dictionary = WeaponDropsScript.make_item(str((si as Dictionary).get("archetype", "")), str((si as Dictionary).get("element", "")))
				if not extra.is_empty():
					ItemRarityScript.roll_item(extra, int((si as Dictionary).get("rarity", 0)))
					extra["rarity"] = int((si as Dictionary).get("rarity", 0))
					if int((si as Dictionary).get("count", 0)) > 1:
						extra["count"] = WeaponDropsScript.scaled_count(str((si as Dictionary).get("archetype", "")), int((si as Dictionary)["count"]))
					(inv_state["items"] as Array).append(extra)
			# Dec 22: classes with "starting_ammo_fraction" (Marine) start every magazine gun at that share of its full ammo
			if profile.has("starting_ammo_fraction"):
				for gi: Variant in [inv_state.get("equipped_weapon", {})] + (inv_state["items"] as Array):
					var gm: Dictionary = WeaponDropsScript.gun_of(gi)
					if not gm.is_empty():
						var rounds := int(round(float(int(gm["size"]) + int(gm["max_reserve"])) * float(profile["starting_ammo_fraction"])))
						(gi as Dictionary)["mag"] = mini(rounds, int(gm["size"]))
						(gi as Dictionary)["reserve"] = maxi(rounds - int(gm["size"]), 0)
			Engine.set_meta(INVENTORY_META_KEY, inv_state.duplicate(true))
	if inv_state.is_empty():
		var sw: Dictionary = profile.get("starting_weapon", {})
		var w_id := str(sw.get("id", "laser_light_blade"))
		var w_model := str(sw.get("model_path", DEFAULT_WEAPON_MODELS.get(w_id, "res://assets/weapons/laser_light_blade.glb")))
		inv_state = {
			"character_id": str(profile.get("id", "armored_astronaut")),
			"character_name": str(profile.get("name", "Nomad")),
			"equipped_weapon": {
				"id": w_id,
				"name": str(sw.get("name", "Laser Light Blade")),
				"icon_path": str(sw.get("icon_path", "res://assets/weapons/laser_light_blade.jpg")),
				"model_path": w_model,
				"category": "RIGHT HAND // STARTER MELEE",
				"description": "Superheated plasma-edge tactical blade issued on station boarding.",
			},
			"items": [],
		}
		Engine.set_meta(INVENTORY_META_KEY, inv_state.duplicate(true))

	var eq: Dictionary = inv_state.get("equipped_weapon", {})
	_equip_weapon_in_hand(eq)
	_set_weapon_visible(not is_sitting)
	if inventory_ui != null and inventory_ui.has_method("refresh_from_state"):
		inventory_ui.call("refresh_from_state", inv_state, inventory_toggle_key)

## Classes with a "palette" in character_roster.gd (Bow, Zweihander) get the split neon body material. Space Nomad has none, so it is untouched.
var _palette_class_id: String = ""
## Dec 22: class run speed (roster "move_speed_mult", Speedy 1.15; 1.0 for everyone else).
func _class_move_mult() -> float:
	return float(CharacterRoster.get_selected_character().get("move_speed_mult", 1.0))

func _apply_class_palette(profile: Dictionary) -> void:
	var pal = profile.get("palette", null)
	var look = profile.get("look", null) # Dec 20: classes with a "look" get a body repaint + the class outfit (class_gear.gd)
	var cid := str(profile.get("id", ""))
	if cid == _palette_class_id or (not (pal is Dictionary) and not (look is Dictionary) and _palette_class_id == ""):
		return
	_palette_class_id = cid
	_apply_class_hat(profile)
	ClassGear.apply(visual, profile)
	for n in visual.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.name.begins_with("ClassGear") or mi.get_parent().name == "Rest":
			continue # outfit pieces keep their own materials
		if look is Dictionary and mi.skin == null:
			continue # the body repaint is for the skinned suit only
		for s in mi.mesh.get_surface_count():
			var key := "pal_%d" % s
			if not mi.has_meta(key): # remember Space Nomad's own material so it can be restored
				mi.set_meta(key, mi.get_surface_override_material(s))
			if pal is Dictionary or look is Dictionary:
				var tex: Texture2D = null
				var orig := mi.get_active_material(s)
				if mi.has_meta("pal_tex_%d" % s):
					tex = mi.get_meta("pal_tex_%d" % s)
				elif orig is StandardMaterial3D:
					tex = (orig as StandardMaterial3D).albedo_texture
					mi.set_meta("pal_tex_%d" % s, tex)
				mi.set_surface_override_material(s, ClassGear.make_body_material(look, tex) if look is Dictionary else CharacterRoster.make_split_material(pal, tex))
			else:
				mi.set_surface_override_material(s, mi.get_meta(key))

## Pointed hat for classes with a "hat" entry (Wizard). Sits on the head bone; removed again when another class is picked.
func _apply_class_hat(profile: Dictionary) -> void:
	var old := visual.find_child("ClassHat", true, false)
	if old != null:
		old.get_parent().remove_child(old)
		old.queue_free()
	var hat = profile.get("hat", null)
	if not (hat is Dictionary):
		return
	var skel := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		return
	var bone := -1
	for b in skel.get_bone_count():
		if skel.get_bone_name(b).to_lower().ends_with("head"):
			bone = b
			break
	if bone < 0:
		return
	var att := BoneAttachment3D.new()
	att.name = "ClassHat"
	skel.add_child(att)
	att.bone_idx = bone
	var mat := StandardMaterial3D.new()
	mat.albedo_color = hat.get("color", Color(0.05, 0.2, 0.8))
	mat.emission_enabled = true
	mat.emission = hat.get("glow", Color(0.1, 0.4, 1.0))
	mat.emission_energy_multiplier = 0.9
	mat.metallic = 0.3
	mat.roughness = 0.45
	var root := Node3D.new()
	att.add_child(root)
	# "offset" is in the rig's rest-pose model space (same frame the totem sockets use), converted into the head bone's space
	var frame := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-float(hat.get("tilt_back_deg", 12.0)))), hat.get("offset", Vector3(0, 0.93, -0.008)))
	root.transform = skel.get_bone_global_rest(bone).affine_inverse() * frame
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

## Hub Character Select: show the clicked class's colors on the bench character (Space Nomad restores the original look).
func preview_class_palette(profile: Dictionary) -> void:
	_apply_class_palette(profile)

func _ensure_loadout_equipped() -> void:
	_initialize_loadout_from_selection(false)

func _equip_weapon_in_hand(weapon_data: Dictionary) -> void:
	if weapon_grip_mount == null:
		return
	var w_id := str(weapon_data.get("id", ""))
	if w_id == "":
		if equipped_weapon_visual != null:
			equipped_weapon_visual.queue_free()
			equipped_weapon_visual = null
		equipped_weapon_id = ""
		return

	if w_id == equipped_weapon_id and equipped_weapon_visual != null:
		return

	if equipped_weapon_visual != null:
		equipped_weapon_visual.queue_free()
		equipped_weapon_visual = null

	if _archetype_holds != null:
		_archetype_holds.call("set_weapon", "", null)
	if str(weapon_data.get("archetype", "")) != "":
		_equip_archetype_in_hand(weapon_data, w_id)
		return
	if str(weapon_data.get("staff", "")) != "": # spell staves are built in code too (staff_models.gd)
		_equip_staff_in_hand(weapon_data, w_id)
		return

	var model_path := str(weapon_data.get("model_path", DEFAULT_WEAPON_MODELS.get(w_id, "")))
	if model_path == "" or not ResourceLoader.exists(model_path):
		return

	var ps := load(model_path) as PackedScene
	if ps == null:
		return

	var holder := Node3D.new()
	holder.name = "EquippedWeapon_" + w_id
	weapon_grip_mount.add_child(holder)

	var blade_inst := ps.instantiate() as Node3D
	# Normalize diagonal AutoSprite blade mesh so its wrapped leather handle grip sits at (0, 0, 0),
	# the blade points straight along +Y, and the glowing red/orange laser cutting edge faces -X.
	blade_inst.rotation.z = deg_to_rad(-23.4)
	blade_inst.position = Vector3(-0.042, 0.432, 0.0)
	holder.add_child(blade_inst)

	_apply_laser_blade_glow(blade_inst)

	var blade_glow_light := OmniLight3D.new()
	blade_glow_light.name = "LaserEdgeLight"
	blade_glow_light.position = Vector3(-0.08, 0.54, 0.0)
	blade_glow_light.light_color = Elements.blade_light_color()
	blade_glow_light.light_energy = 0.72
	blade_glow_light.omni_range = 1.35
	holder.add_child(blade_glow_light)

	equipped_weapon_visual = holder
	equipped_weapon_id = w_id

## Archetype weapons (weapon_drops.gd items: "archetype" key, no .glb) are built in code in their rarity and element, and
## Space Nomad takes that weapon's hold stance (weapon_hold_poses.gd).
func _equip_archetype_in_hand(weapon_data: Dictionary, w_id: String) -> void:
	var m: Node = WeaponDropsScript.manager()
	var arch := str(weapon_data.get("archetype", ""))
	m.set("active_rarity", clampi(int(weapon_data.get("rarity", 0)), 0, 4))
	m.set("active_element", str(weapon_data.get("element", "")))
	var holder := Node3D.new()
	holder.name = "EquippedWeapon_" + w_id
	weapon_grip_mount.add_child(holder)
	var model: Node3D = m.call("build_model", arch)
	model.scale = Vector3.ONE * maxf(archetype_weapon_scale, 0.05)
	holder.add_child(model)
	equipped_weapon_visual = holder
	equipped_weapon_id = w_id
	if _archetype_holds == null:
		_archetype_holds = HoldPosesScript.new()
		_archetype_holds.name = "WeaponHoldPoses"
		add_child(_archetype_holds)
		_archetype_holds.call("setup", self)
	_archetype_holds.call("set_weapon", arch, model)

## Spell staves (spell_system.gd items: "staff" key = Fire / Ice / Earth / Water / Electricity / Cosmic).
func _equip_staff_in_hand(weapon_data: Dictionary, w_id: String) -> void:
	var holder := Node3D.new()
	holder.name = "EquippedWeapon_" + w_id
	weapon_grip_mount.add_child(holder)
	var model: Node3D = SpellSystemScript.build_staff_model(str(weapon_data.get("staff", "")))
	model.scale = Vector3.ONE * maxf(staff_hand_scale, 0.05)
	model.position = Vector3(0.0, staff_grip_shift * maxf(staff_hand_scale, 0.05), 0.0)
	holder.add_child(model)
	equipped_weapon_visual = holder
	equipped_weapon_id = w_id

func _setup_spell_system() -> void:
	spell_system = SpellSystemScript.new()
	spell_system.name = "SpellSystem"
	add_child(spell_system)
	spell_system.call("setup", self)

## Point the loaded spell orbs circle around: above the head, clear of the crowned totem.
func get_spell_orbit_anchor() -> Vector3:
	if _spell_head_skeleton == null or not is_instance_valid(_spell_head_skeleton):
		_spell_head_skeleton = visual.find_child("Skeleton3D", true, false) as Skeleton3D
		_spell_head_bone = -1
		if _spell_head_skeleton != null:
			for b in _spell_head_skeleton.get_bone_count():
				if _spell_head_skeleton.get_bone_name(b).to_lower().ends_with("head"):
					_spell_head_bone = b
					break
	if _spell_head_skeleton != null and _spell_head_bone >= 0:
		return _spell_head_skeleton.global_transform * _spell_head_skeleton.get_bone_global_pose(_spell_head_bone).origin + Vector3(0.0, spell_orbit_height, 0.0)
	return global_position + Vector3(0.0, 1.6 + spell_orbit_height, 0.0)

func _apply_laser_blade_glow(weapon_node: Node3D) -> void:
	var blade_shader := Shader.new()
	blade_shader.code = """shader_type spatial;
uniform sampler2D base_tex : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 glow_color = vec3(1.0, 0.1, 0.05); // Elements keeps this on the equipped weapon element's blade color
void fragment() {
	vec4 c = texture(base_tex, UV);
	METALLIC = 0.58;
	ROUGHNESS = 0.36;
	float plasma_edge = smoothstep(0.52, 0.84, c.r) * smoothstep(0.18, 0.45, c.r - c.b);
	ALBEDO = mix(c.rgb, glow_color * c.r, plasma_edge);
	EMISSION = glow_color * c.r * plasma_edge * 2.25;
}
"""
	for n in weapon_node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var orig := mi.get_active_material(s)
			if orig is StandardMaterial3D and (orig as StandardMaterial3D).albedo_texture != null:
				var sm := ShaderMaterial.new()
				sm.shader = blade_shader
				sm.set_shader_parameter("base_tex", (orig as StandardMaterial3D).albedo_texture)
				sm.set_shader_parameter("glow_color", Elements.slash_tint())
				mi.set_surface_override_material(s, sm)

func _set_weapon_visible(vis: bool) -> void:
	if weapon_grip_mount != null:
		weapon_grip_mount.visible = vis and (equipped_weapon_visual != null)

func _setup_inventory_ui() -> void:
	inventory_ui = PlayerInventoryUIScript.new()
	inventory_ui.name = "PlayerInventoryUI"
	add_child(inventory_ui)
	inventory_ui.connect("loadout_changed", _on_inventory_loadout_changed)
	inventory_ui.connect("close_requested", func() -> void:
		if (controls_enabled and not is_sitting) or early_inventory_ok:
			_set_inventory_open(false, DisplayServer.get_name() != "headless")
	)

func _on_inventory_loadout_changed(inv_state: Dictionary) -> void:
	armor_stats = (inv_state.get("armor_stats", {}) as Dictionary).duplicate()
	_equip_weapon_in_hand(inv_state.get("equipped_weapon", {}))
	_set_weapon_visible(not is_sitting)

func _set_inventory_open(open: bool, update_mouse_mode: bool = true) -> void:
	inventory_open = open
	if open and inventory_ui != null and inventory_ui.has_method("refresh_from_state"):
		var inv_state: Dictionary = Engine.get_meta(INVENTORY_META_KEY) if Engine.has_meta(INVENTORY_META_KEY) else {}
		inventory_ui.call("refresh_from_state", inv_state, inventory_toggle_key)
	if inventory_ui != null and inventory_ui.has_method("set_open"):
		inventory_ui.call("set_open", open)
	if update_mouse_mode and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED

func _is_offhand_swap_event(event: InputEventKey) -> bool:
	var code := OS.find_keycode_from_string(offhand_swap_key.strip_edges().to_upper())
	if code == KEY_NONE:
		code = KEY_G
	return event.keycode == code or event.physical_keycode == code

func _is_inventory_toggle_event(event: InputEventKey) -> bool:
	var key_str := inventory_toggle_key.strip_edges().to_upper()
	if key_str == "":
		key_str = "Tab"
	var target_code := OS.find_keycode_from_string(key_str)
	if target_code == KEY_NONE:
		target_code = KEY_TAB
	return event.keycode == target_code or event.physical_keycode == target_code

func _setup_character_rim() -> void:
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

func _setup_animations() -> void:
	anim_player = visual.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim_player == null:
		return

	var crouch_fallback: StringName = &""
	for clip_name in anim_player.get_animation_list():
		var clip := anim_player.get_animation(clip_name)
		var lower := clip_name.to_lower()
		if "sprint" in lower or "run" in lower:
			sprint_anim = clip_name
			if clip != null:
				clip.loop_mode = Animation.LOOP_LINEAR
		elif "sit" in lower:
			sit_anim = clip_name
			if clip != null:
				clip.loop_mode = Animation.LOOP_LINEAR
		elif "crouch" in lower:
			crouch_fallback = clip_name
			if clip != null:
				clip.loop_mode = Animation.LOOP_LINEAR
		elif lower == "jump_loop" or lower == "jump":
			jump_anim = clip_name
			if clip != null:
				clip.loop_mode = Animation.LOOP_LINEAR
		elif lower == "idle" or "idle_loop" in lower:
			idle_anim = clip_name
			if clip != null:
				clip.loop_mode = Animation.LOOP_LINEAR

	if sit_anim == &"" and crouch_fallback != &"":
		sit_anim = crouch_fallback

	_load_land_roll_clip()
	if blade_grip_fix_enabled:
		BladeGripFix.apply(anim_player, blade_grip_fix_dir, blade_grip_fix_clips)

	if idle_anim != &"":
		anim_player.play(idle_anim)
	elif sprint_anim != &"":
		anim_player.play(sprint_anim)

## Adds the Mixamo dodge roll (a Soulslike shoulder roll) to the model's AnimationPlayer as "nomad/roll".
func _load_land_roll_clip() -> void:
	_land_roll_clip = &""
	if anim_player == null or roll_anim_path == "" or not ResourceLoader.exists(roll_anim_path):
		return
	var clip := load(roll_anim_path) as Animation
	if clip == null:
		return
	if not anim_player.has_animation_library(&"nomad"):
		anim_player.add_animation_library(&"nomad", AnimationLibrary.new())
	var lib := anim_player.get_animation_library(&"nomad")
	if not lib.has_animation(&"roll"):
		lib.add_animation(&"roll", clip)
	_land_roll_clip = &"nomad/roll"

func _input(event: InputEvent) -> void:
	if early_inventory_ok and not controls_enabled and event is InputEventKey and event.pressed and not event.echo:
		if _is_inventory_toggle_event(event) or (inventory_open and event.keycode == KEY_ESCAPE):
			_set_inventory_open(not inventory_open, DisplayServer.get_name() != "headless")
			get_viewport().set_input_as_handled()
		return
	if not controls_enabled or is_sitting:
		return
	if not inventory_open and spell_system != null and bool(spell_system.call("handle_input", event)):
		get_viewport().set_input_as_handled() # staff held: right-click loads / charges, left-click shoots (no blade slash)
		return
	if offhand_wheel_toggle and not inventory_open and event is InputEventMouseButton and event.pressed \
			and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		if inventory_ui != null and inventory_ui.has_method("swap_offhand") and bool(inventory_ui.call("swap_offhand")):
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if _is_inventory_toggle_event(event):
			_set_inventory_open(not inventory_open, DisplayServer.get_name() != "headless")
			get_viewport().set_input_as_handled()
		elif not inventory_open and _is_offhand_swap_event(event):
			if inventory_ui != null and inventory_ui.has_method("swap_offhand") and bool(inventory_ui.call("swap_offhand")):
				get_viewport().set_input_as_handled()
		elif inventory_open and event.keycode == KEY_ESCAPE:
			_set_inventory_open(false, DisplayServer.get_name() != "headless")
			get_viewport().set_input_as_handled()
		elif event.physical_keycode == roll_key or event.keycode == roll_key:
			if _try_start_roll():
				get_viewport().set_input_as_handled()
			elif _roll_timing_blocked():
				# Too early (cooldown / mid-roll / mid-slash / airborne): remember the press briefly.
				_roll_buffer_until_msec = Time.get_ticks_msec() + int(input_buffer_window * 1000.0)
				get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if not controls_enabled or is_sitting or inventory_open:
		return
	var click_mode := is_click_to_move()
	var orbit := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED if not click_mode else Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE)
	if event is InputEventMouseMotion and orbit:
		camera_pivot.rotation.y -= event.relative.x * mouse_sensitivity
		camera_pivot.rotation.x = clampf(
			camera_pivot.rotation.x - event.relative.y * mouse_sensitivity,
			deg_to_rad(min_pitch_deg),
			deg_to_rad(max_pitch_deg)
		)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif click_mode and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_pick_ground_point(event.position)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not click_mode:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

@export_group("Aim Camera")
## While an aim crosshair is up (bow, guns, staff) the camera slides a little over the right shoulder so the character is out of the way.
@export var shoulder_cam_enabled: bool = true
@export var shoulder_cam_side: float = 0.7
@export var shoulder_cam_up: float = 0.12
@export var shoulder_cam_speed: float = 8.0
var _cross_nodes: Array = []
var _cross_scan_msec: int = 0
var _shoulder_off: Vector3 = Vector3.ZERO
var _shoulder_applied: Vector3 = Vector3.ZERO

func _aim_crosshair_up() -> bool:
	var now := Time.get_ticks_msec()
	if _cross_nodes.is_empty() or now - _cross_scan_msec > 1000:
		_cross_scan_msec = now
		_cross_nodes.clear()
		for nm in ["AimCrosshair", "StaffCrosshair"]:
			var layer := get_tree().root.find_child(nm, true, false)
			if layer != null:
				for c in layer.get_children():
					if c is Control:
						_cross_nodes.append(c)
	for c in _cross_nodes:
		if is_instance_valid(c) and (c as Control).is_visible_in_tree():
			return true
	return false

func _update_shoulder_cam(delta: float) -> void:
	# The SpringArm3D rewrites its camera's position and train_car_wobble.gd rewrites the arm's position every frame,
	# so the slide is applied to the CameraPivot. The offset is tracked separately and added/removed as a delta, so cars
	# that move the pivot themselves (hub, kart, doom...) keep working. It is turned by the camera yaw (right = screen-right).
	var target := Vector3.ZERO
	if shoulder_cam_enabled and not is_click_to_move() and _aim_crosshair_up():
		target = Vector3(shoulder_cam_side, shoulder_cam_up, 0.0)
	var cur_local := _shoulder_off
	var next_local := cur_local.lerp(target, 1.0 - exp(-shoulder_cam_speed * delta))
	var applied := Basis(Vector3.UP, camera_pivot.rotation.y) * next_local # yaw changes every frame, so track what is applied now
	camera_pivot.position += applied - _shoulder_applied
	_shoulder_applied = applied
	_shoulder_off = next_local

func _physics_process(delta: float) -> void:
	_update_shoulder_cam(delta)
	if is_sitting or not controls_enabled:
		return

	if not is_on_floor():
		velocity.y -= gravity * delta

	if is_rolling:
		if Time.get_ticks_msec() >= _roll_end_msec:
			_end_roll()
		else:
			# Ease the burst out so the roll flows into walking instead of snapping to it.
			var t := 1.0 - float(_roll_end_msec - Time.get_ticks_msec()) / 1000.0 / maxf(_roll_dur, 0.05)
			t = clampf(t, 0.0, 1.0)
			var spd := _roll_speed_now * (1.1 - 0.55 * t * t)
			velocity.x = _roll_dir.x * spd
			velocity.z = _roll_dir.z * spd
			move_and_slide()
			return

	# Buffered roll: fire as soon as cooldown / action allows.
	if _roll_buffer_until_msec > 0:
		var now_ms := Time.get_ticks_msec()
		if now_ms > _roll_buffer_until_msec:
			_roll_buffer_until_msec = 0
		elif not _roll_timing_blocked():
			_roll_buffer_until_msec = 0
			if _try_start_roll():
				move_and_slide()
				return

	if inventory_open:
		velocity.x = move_toward(velocity.x, 0.0, acceleration * delta)
		velocity.z = move_toward(velocity.z, 0.0, acceleration * delta)
		_play_clip(idle_anim)
		move_and_slide()
		return

	var right := 1.0 if (Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)) else 0.0
	var left := 1.0 if (Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)) else 0.0
	var back := 1.0 if (Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)) else 0.0
	var forward := 1.0 if (Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)) else 0.0

	var raw_input := Vector2(right - left, back - forward).limit_length(1.0)
	var yaw_basis := Basis(Vector3.UP, camera_pivot.rotation.y)
	var move_dir := yaw_basis * Vector3(raw_input.x, 0.0, raw_input.y)

	# Click to Move: walk toward the right-clicked ground point (WASD input cancels it).
	if has_click_target:
		var to_target := click_target - global_position
		to_target.y = 0.0
		if raw_input != Vector2.ZERO or to_target.length() < CLICK_ARRIVE_DIST or not is_click_to_move():
			has_click_target = false
		else:
			move_dir = to_target.normalized()
			if click_auto_jump and not _click_auto_jump(move_dir):
				has_click_target = false
				move_dir = Vector3.ZERO
			if has_click_target and click_auto_attack:
				_click_auto_attack()
			# Give up when blocked by an obstacle so the player doesn't push against it forever.
			if Vector2(velocity.x, velocity.z).length() < 0.4 and get_real_velocity().length() < 0.4:
				click_stuck_time += delta
				if click_stuck_time > 0.6:
					has_click_target = false
			else:
				click_stuck_time = 0.0

	var swimming := _is_swimming()
	var spd_mult := CheatState.speed_mult() * _slow_mult() * _class_move_mult() # Speed cheat / enemy slow: scales target speed and acceleration together
	if swimming:
		velocity.x = move_toward(velocity.x, move_dir.x * move_speed * spd_mult, acceleration * spd_mult * delta)
		velocity.z = move_toward(velocity.z, move_dir.z * move_speed * spd_mult, acceleration * spd_mult * delta)
	else:
		# Smooth ground movement: blend the horizontal velocity vector toward the target. Speeding up / turning uses
		# move_accel, easing off uses move_decel, so starts and stops have a short, natural curve instead of a snap.
		var cur := Vector2(velocity.x, velocity.z)
		var tgt := Vector2(move_dir.x, move_dir.z) * move_speed * spd_mult
		var rate := (move_accel if tgt.length() >= cur.length() - 0.01 else move_decel) * spd_mult
		cur = cur.move_toward(tgt, rate * delta)
		velocity.x = cur.x
		velocity.z = cur.y

	if jump_enabled and is_on_floor() and Input.is_physical_key_pressed(KEY_SPACE):
		velocity.y = jump_velocity

	var is_moving := move_dir.length_squared() > 0.001
	var action_active := Time.get_ticks_msec() < action_clip_until_msec
	if is_moving:
		var target_yaw := atan2(move_dir.x, move_dir.z)
		if not action_active:
			visual.rotation.y = lerp_angle(visual.rotation.y, target_yaw, 1.0 - exp(-turn_smoothness * delta))
	if not action_active:
		if not is_on_floor() and jump_anim != &"":
			_play_clip(jump_anim)
		elif is_moving:
			_play_clip(sprint_anim)
		else:
			_play_clip(idle_anim)

	# Procedural fallback: lean into the run (land only; roll and swim own the model's tilt).
	if not swimming and not is_rolling and not action_active:
		var hs := Vector2(velocity.x, velocity.z).length()
		var lean_target := deg_to_rad(run_lean_degrees) * clampf(hs / maxf(move_speed, 0.1), 0.0, 1.2)
		_lean = lerpf(_lean, lean_target, 1.0 - exp(-10.0 * delta))
		visual.rotation.x = _lean

	move_and_slide()

## Ground probe at p's (x, z): {"ok": floor found, "hazard": floor there damages the player}. Hazards come from the parent car's
## optional is_damaging_at(point) method (lava_car_1, cryo_car_1).
func _probe_ground(p: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, global_position.y + 1.5, p.z), Vector3(p.x, global_position.y - 6.0, p.z))
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return {"ok": false, "hazard": false}
	var car := get_parent()
	var hz := car != null and car.has_method("is_damaging_at") and bool(car.call("is_damaging_at", hit["position"]))
	return {"ok": true, "hazard": hz}

## Click-move helper. Returns false when damaging floor is ahead and can't be cleared (caller stops the walk).
func _click_auto_jump(dir: Vector3) -> bool:
	var car := get_parent()
	if car == null or not car.has_method("is_damaging_at") or not is_on_floor() or is_rolling:
		return true
	var flat := Vector3(dir.x, 0.0, dir.z).normalized()
	var haz_ahead := false
	var d := 0.3
	while d <= maxf(hazard_jump_lead, 0.3):
		if _probe_ground(global_position + flat * d)["hazard"]:
			haz_ahead = true
			break
		d += 0.3
	if not haz_ahead:
		return true
	if _probe_ground(global_position)["hazard"]:
		return true # already in it: keep going, the shortest way out beats standing still
	var can_jump := jump_enabled and gravity > 0.0
	if can_jump:
		var spd_mult := CheatState.speed_mult() * _class_move_mult()
		var air_time := 2.0 * jump_velocity / gravity
		var cur := Vector2(velocity.x, velocity.z).length()
		var reach_speed := minf(move_speed * spd_mult, cur + move_accel * spd_mult * air_time * 0.5)
		var land := reach_speed * air_time * hazard_landing_factor
		var lp := _probe_ground(global_position + flat * land)
		if lp["ok"] and not lp["hazard"]:
			velocity.y = jump_velocity
			return true
	return not hazard_stop_when_unsafe

## Click-move helper: swing the blade at the nearest enemy in range (uses the car's own slash, so cooldown/damage/SFX are unchanged).
func _click_auto_attack() -> void:
	var car := get_parent()
	if car == null or not car.has_method("_try_slash") or action_clip_until_msec > Time.get_ticks_msec() or equipped_weapon_id == "":
		return
	var best: Node3D = null
	var best_d := auto_attack_radius
	for n in get_tree().get_nodes_in_group("blade_target"):
		var t := n as Node3D
		if t == null or not t.has_method("get_hit_center") or not bool(t.get("alive")):
			continue
		var scr := t.get_script() as Script
		if scr != null and auto_attack_ignore_scripts.has(scr.resource_path.get_file()):
			continue
		var to := t.global_position - global_position
		to.y = 0.0
		if to.length() < best_d:
			best_d = to.length()
			best = t
	if best == null or _click_auto_attacked:
		return
	_click_auto_attacked = true
	var f := best.global_position - global_position
	f.y = 0.0
	_auto_face_dir = f.normalized()
	_auto_face_until_msec = Time.get_ticks_msec() + 100
	car.call("_try_slash")

func _is_swimming() -> bool:
	return get_parent() != null and get_parent().get_node_or_null("OceanSwim") != null

## True when a roll press can't fire yet purely because of timing (not stamina): cooldown, mid-roll, mid-slash, airborne.
func _roll_timing_blocked() -> bool:
	if not roll_enabled or is_sitting or inventory_open or not controls_enabled or PlayerHealth.is_dead:
		return false
	var now := Time.get_ticks_msec()
	return is_rolling or now < _roll_ready_msec or now < action_clip_until_msec or (not is_on_floor() and not _is_swimming())

var _slow_factor: float = 1.0
var _slow_until_msec: int = 0

## Temporary movement slow (e.g. the Lord of Snow's chill). factor 0.5 = half speed; a stronger slow is never replaced by a weaker one.
func apply_slow(factor: float, duration: float) -> void:
	var now := Time.get_ticks_msec()
	factor = clampf(factor, 0.05, 1.0)
	if now >= _slow_until_msec or factor <= _slow_factor:
		_slow_factor = factor
	_slow_until_msec = maxi(_slow_until_msec, now + int(duration * 1000.0))

func _slow_mult() -> float:
	return _slow_factor if Time.get_ticks_msec() < _slow_until_msec else 1.0

## Used by health_hud.gd: smooths/scales walk-run playback speed with actual movement speed.
func scale_anim_speed(base: float) -> float:
	var ratio := clampf(Vector2(velocity.x, velocity.z).length() / maxf(move_speed, 0.1), 0.35, 1.2)
	var target := lerpf(1.0, ratio, anim_speed_scale_strength)
	_anim_speed_smooth = lerpf(_anim_speed_smooth, target, 0.15)
	return base * _anim_speed_smooth

## Dodge roll: dash in the held movement direction (or the facing direction), brief i-frames, costs OVER CHARGE.
func _try_start_roll() -> bool:
	if not roll_enabled or is_rolling or is_sitting or inventory_open or not controls_enabled:
		return false
	var in_water := get_parent() != null and get_parent().get_node_or_null("OceanSwim") != null
	if PlayerHealth.is_dead or (not in_water and not is_on_floor()):
		return false
	var now := Time.get_ticks_msec()
	if now < _roll_ready_msec or now < action_clip_until_msec:
		return false
	var have := PlayerOvercharge.current_value()
	var power := 1.0 # weaker/shorter recovery roll when low on OVER CHARGE
	if PlayerOvercharge.exhausted or have < roll_stamina_cost * roll_stamina_cost_multiplier:
		if not allow_low_stamina_roll or have <= 0.0:
			PlayerOvercharge.flash_denied()
			return false
		power = clampf(have / maxf(roll_stamina_cost * roll_stamina_cost_multiplier, 0.01), 0.35, 1.0)

	var right := 1.0 if (Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)) else 0.0
	var left := 1.0 if (Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)) else 0.0
	var back := 1.0 if (Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)) else 0.0
	var forward := 1.0 if (Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)) else 0.0
	var raw_input := Vector2(right - left, back - forward)
	var dir := Basis(Vector3.UP, camera_pivot.rotation.y) * Vector3(raw_input.x, 0.0, raw_input.y)
	dir.y = 0.0
	if dir.length_squared() < 0.001 and has_click_target:
		dir = click_target - global_position
		dir.y = 0.0
	if dir.length_squared() < 0.001:
		dir = get_facing_direction()
	_roll_dir = dir.normalized()
	has_click_target = false

	# Draws from OVER CHARGE (also pauses its regen for overcharge_regen_delay). A low-stamina roll drains the rest to 0.
	PlayerOvercharge.drain(roll_stamina_cost * roll_stamina_cost_multiplier if power >= 1.0 else have)
	var dur := roll_duration * power
	_roll_dur = dur
	_lean = 0.0
	_roll_speed_now = roll_speed * (0.6 + 0.4 * power)
	PlayerHealth.start_roll_iframes(roll_i_frames)

	is_rolling = true
	_roll_in_water = in_water
	_roll_end_msec = now + int(dur * 1000.0)
	_roll_ready_msec = _roll_end_msec + int(roll_cooldown * 1000.0)
	action_clip_until_msec = _roll_end_msec # locks locomotion facing/animation while rolling

	visual.rotation.y = atan2(_roll_dir.x, _roll_dir.z)
	if _roll_tween != null and _roll_tween.is_valid():
		_roll_tween.kill()
	if not in_water and _land_roll_clip != &"":
		# Land, Mixamo shoulder roll: the animation does the whole tumble, timed so its roll part ends with the dodge and
		# its get-up blends into walking (see _play_clip). No model flip on top.
		visual.rotation.x = 0.0
		visual.rotation.z = 0.0
		visual.position = Vector3.ZERO
		var clip := anim_player.get_animation(_land_roll_clip)
		var roll_part := float(clip.get_meta("roll_end", clip.length))
		var again := anim_player.current_animation == _land_roll_clip
		anim_player.play(_land_roll_clip, roll_anim_blend_in, roll_part / maxf(dur, 0.05))
		if again:
			anim_player.seek(0.0, true) # back-to-back roll: start the tumble over
		return true
	# A "roll" clip is used if the model has one; otherwise sprint legs + a tumble of the model.
	var roll_clip: StringName = &""
	if anim_player != null:
		for c in [&"roll", &"dodge_roll", &"dodge", &"Roll"]:
			if anim_player.has_animation(c):
				roll_clip = c
				break
	_play_clip(roll_clip if roll_clip != &"" else sprint_anim)
	if _roll_tween != null and _roll_tween.is_valid():
		_roll_tween.kill()
	# Land: forward flip (x). Water: barrel roll (z), because ocean_swim.gd owns visual.rotation.x every frame.
	visual.rotation.x = 0.0 if not in_water else visual.rotation.x
	visual.rotation.z = 0.0
	_roll_tween = create_tween()
	if in_water:
		_roll_tween.tween_property(visual, "rotation:z", TAU, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	else:
		# The model pivots at the feet, so a plain flip dips the body through the floor. Pivot around the body
		# centre instead (lift the model while it tumbles) and keep the collider/body on the ground.
		_roll_tween.tween_method(_set_roll_flip, 0.0, TAU, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_roll_tween.tween_callback(_reset_roll_pose.bind(in_water))
	return true

func _set_roll_flip(angle: float) -> void:
	visual.rotation.x = angle
	var off := Vector3(0.0, roll_body_center_height * (1.0 - cos(angle)), -roll_body_center_height * sin(angle))
	# Keep the tumble above the floor: never let the offset push the feet/body below its resting height.
	off.y = maxf(off.y, 0.0)
	visual.position = Basis(Vector3.UP, visual.rotation.y) * off

func _reset_roll_pose(in_water: bool) -> void:
	visual.rotation.z = 0.0
	if not in_water:
		visual.rotation.x = 0.0
		visual.position = Vector3.ZERO

func _end_roll() -> void:
	if not is_rolling:
		return
	is_rolling = false
	if _roll_tween != null and _roll_tween.is_valid():
		_roll_tween.kill()
	visual.rotation.z = 0.0
	if not _roll_in_water:
		visual.rotation.x = 0.0
		visual.position = Vector3.ZERO
	action_clip_until_msec = mini(action_clip_until_msec, Time.get_ticks_msec())

## Turns the character to face where the camera is looking (used right before a melee slash).
func face_camera_forward() -> void:
	if Time.get_ticks_msec() < _auto_face_until_msec and _auto_face_dir != Vector3.ZERO:
		visual.rotation.y = atan2(_auto_face_dir.x, _auto_face_dir.z)
		return
	visual.rotation.y = camera_pivot.rotation.y + PI

## Direction (world space, horizontal) the character model is facing.
func get_facing_direction() -> Vector3:
	var f := visual.global_transform.basis.z
	f.y = 0.0
	return f.normalized() if f.length_squared() > 0.0001 else Vector3(0.0, 0.0, -1.0)

## Dec 20: Laser Light Blade 3-hit chain: slash (right to left), slash (left to right), then a sword_dash lunge finisher
## (+50% Over Charge on the finisher). The chain restarts after laser_combo_reset_idle seconds without a swing. The cars'
## own slash (hit marker, flash + flinch, blade_grip_fix clips a/b) is unchanged; this only swaps which clip plays.
@export_group("Laser Light Blade Combo")
@export var laser_combo_enabled: bool = true
@export var laser_combo_reset_idle: float = 0.5
@export var laser_finisher_clip: StringName = &"sword_dash"
@export var laser_finisher_clip_path: String = "res://animations/item_anims/sword_dash.res"
var _laser_hit: int = 0
var _laser_last_msec: int = 0

func _laser_combo_clip(clip_name: StringName) -> StringName:
	if not laser_combo_enabled or equipped_weapon_id != "laser_light_blade" or not SLASH_CLIP_DIRECTIONS.has(clip_name) or anim_player == null:
		return clip_name
	var now := Time.get_ticks_msec()
	if now - _laser_last_msec > int(laser_combo_reset_idle * 1000.0):
		_laser_hit = 0
	_laser_last_msec = now
	var n := _laser_hit
	_laser_hit = (_laser_hit + 1) % 3
	if n == 0:
		return &"sword_regular_a" if anim_player.has_animation(&"sword_regular_a") else clip_name
	if n == 1:
		return &"sword_regular_b" if anim_player.has_animation(&"sword_regular_b") else clip_name
	if not anim_player.has_animation(laser_finisher_clip) and ResourceLoader.exists(laser_finisher_clip_path):
		var lib := anim_player.get_animation_library(&"")
		var a := load(laser_finisher_clip_path) as Animation
		if lib != null and a != null:
			lib.add_animation(laser_finisher_clip, a)
	if not anim_player.has_animation(laser_finisher_clip):
		return clip_name
	PlayerOvercharge.drain(PlayerOvercharge.blade_attack_stamina_cost * (PlayerOvercharge.combo_finisher_cost_multiplier - 1.0))
	return laser_finisher_clip

## Plays a one-shot clip (e.g. a blade slash) over locomotion. Returns its duration in seconds, or 0.0 if the clip is missing.
func play_action_clip(clip_name: StringName, speed: float = 1.0) -> float:
	clip_name = _laser_combo_clip(clip_name)
	if anim_player == null or not anim_player.has_animation(clip_name):
		return 0.0
	var spd := maxf(speed, 0.05)
	var dur := anim_player.get_animation(clip_name).length / spd
	anim_player.play(clip_name, 0.04, spd)
	action_clip_until_msec = Time.get_ticks_msec() + int(dur * 1000.0)
	if SLASH_CLIP_DIRECTIONS.has(clip_name):
		_start_directional_slash(float(SLASH_CLIP_DIRECTIONS[clip_name]), dur)
	return dur

## Tilt (radians, around the facing axis) of the slash arc: the side the blade swings toward is raised.
func get_slash_arc_roll() -> float:
	return slash_direction * deg_to_rad(blade_directional_light_angle)

## Turns the blade's glowing edge into the swing and sweeps a light from one side to the other, in step with the cars' slash arc.
func _start_directional_slash(dir: float, clip_time: float) -> void:
	slash_direction = dir
	if equipped_weapon_visual == null:
		return
	if _slash_tween != null and _slash_tween.is_valid():
		_slash_tween.kill()
	var blade := equipped_weapon_visual
	_slash_tween = blade.create_tween()
	_slash_tween.tween_property(blade, "rotation:y", dir * deg_to_rad(blade_directional_light_angle), 0.08)
	_slash_tween.tween_interval(maxf(clip_time - 0.2, 0.05))
	_slash_tween.tween_property(blade, "rotation:y", 0.0, 0.12)
	if blade_sweep_light_energy <= 0.0:
		return
	var light := OmniLight3D.new()
	light.name = "SlashSweepLight"
	light.light_color = Elements.blade_light_color()
	light.omni_range = 3.2
	add_child(light)
	_move_sweep_light(0.0, light, dir)
	var tw := light.create_tween()
	tw.tween_method(_move_sweep_light.bind(light, dir), 0.0, 1.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(light, "light_energy", 0.0, 0.12)
	tw.tween_callback(light.queue_free)

## progress 0..1 along the same -83..83 degree path as the slash arc (car_base.gd arc shader).
func _move_sweep_light(progress: float, light: OmniLight3D, dir: float) -> void:
	var facing := get_facing_direction()
	var right := facing.cross(Vector3.UP)
	var a := dir * lerpf(-1.45, 1.45, progress)
	var off := right * sin(a) * 1.6 + facing * (0.35 + cos(a) * 1.6)
	off.y = 1.0 + sin(a) * 1.6 * tan(get_slash_arc_roll())
	light.global_position = global_position + off
	light.light_energy = blade_sweep_light_energy * lerpf(0.35, 1.0, sin(progress * PI))

func _play_clip(clip_name: StringName) -> void:
	if anim_player == null or clip_name == &"":
		return
	if anim_player.current_animation != clip_name:
		var blend := anim_blend_time
		if _land_roll_clip != &"" and anim_player.current_animation == _land_roll_clip:
			blend = roll_anim_blend_out # ease out of the roll's get-up
		anim_player.play(clip_name, blend)
