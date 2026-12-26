extends "res://scripts/car_base.gd"
## Mirror Car (mirror_car_1), rebuilt 2026-12-14 after two reference pictures.
##   1. The illusion: an endless mirror-flat expanse of sky and cloud with a lone industrial door on a glass lane
##      (mirror_sky_void.gd). Walk as far as you like: the door always stays `door_illusion_distance` away.
##   2. Strike it: every Laser Light Blade attack cracks the glass of the illusion (knife slash, hit marker, a crack star).
##      After `shatter_attacks_required` attacks the car rumbles (camera shake, spreading cracks, rising roar) for
##      `rumble_duration` seconds, then the picture shatters into `glass_shard_count` pieces that fall away while glass rains
##      down (mirror_shatter_fx.gd).
##   3. Behind it is the real car: an ordinary passenger carriage at night (mirror_passenger_car.gd). Its EXIT doors slide
##      open and lead on to the next car as usual.
## Kept from the shared car base: Laser Light Blade, Over Charge, Data Chips HUD, element banner, hidden chest, exit flow.
## Only Space Nomad's own attacks break it: nothing else (walking, time, the Free Door cheat) shortcuts the illusion.
## Previous version (mirror world + reflective mobs): backups/mirror_sky_rework/mirror_car_1.gd

const SkyVoidScript := preload("res://scripts/mirror_sky_void.gd")
const PassengerCarScript := preload("res://scripts/mirror_passenger_car.gd")
const ShatterFxScript := preload("res://scripts/mirror_shatter_fx.gd")
const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")

## How much of the normal train-car sway is left in the void (the illusion barely moves) and how far it builds while rumbling.
const VOID_WOBBLE := 0.35
const RUMBLE_WOBBLE := 1.8

@export_group("Mirror Shatter")
## Blade attacks it takes to break the illusion.
@export_range(1, 100) var shatter_attacks_required: int = 10
## Seconds the car rumbles and cracks before it shatters.
@export_range(0.3, 10.0, 0.1) var rumble_duration: float = 2.6
## Pieces the view breaks into (the same number of small glass pieces also rain down in the car).
@export_range(8, 600) var glass_shard_count: int = 160
## Fall acceleration of the glass, m/s².
@export_range(0.5, 40.0, 0.1) var glass_shard_gravity: float = 9.8
## Volume of the crack, rumble and shatter sounds (on the SFX bus). 1 = normal.
@export_range(0.0, 2.0, 0.01) var shatter_sfx_volume: float = 1.0
## How far ahead the door always stays, in metres.
@export_range(8.0, 150.0, 0.5) var door_illusion_distance: float = 34.0
## How solid Space Nomad's reflection in the glass floor is (0 = none, 1 = perfect mirror).
@export_range(0.0, 1.0, 0.01) var mirror_reflection_strength: float = 1.0

enum Phase { VOID, RUMBLE, SHATTER, ROOM }

var sky_void: Node3D
var passenger: Node3D
var fx: Node
var world_env: WorldEnvironment
var room_env: Environment
var wobble: Node
var _phase: int = Phase.VOID
var _attacks: int = 0
var _pending_glass_hits: int = 0
var _rumble_t: float = 0.0
var _walked: float = 0.0
var _last_z: float = 0.0
var _hinted: bool = false
var _wobble_base: Dictionary = {}
var _refl_key: String = ""
var _refl_check: float = 0.0

func _init() -> void:
	car_display_name = "ENTERING: MIRROR CAR"
	car_element = "Earth" # same element the banner showed before the rebuild

func _init_theme() -> void:
	car_title = "MIRROR CAR"
	accent = Color(0.55, 0.9, 1.3)
	hit_text_color = Color(0.85, 0.97, 1.0)
	has_ceiling = false

func _start_prompt() -> String:
	return "THE EXIT IS AHEAD"

func _counter_text() -> String:
	match _phase:
		Phase.VOID:
			if _attacks <= 0:
				return "EXIT // OUT OF REACH"
			return "THE GLASS IS CRACKING  %d / %d" % [_attacks, shatter_attacks_required]
		_:
			return "THE GLASS IS BREAKING"

## No top counter in this car unless helper text is switched on: nothing on screen tells the player what to do.
func _update_counter() -> void:
	super._update_counter()
	if counter_label != null:
		counter_label.visible = _helpers_on()

# ---------------------------------------------------------------- build

func _build_environment() -> void:
	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	add_child(world_env)
	room_env = Environment.new()
	room_env.background_mode = Environment.BG_COLOR
	room_env.background_color = Color(0.02, 0.03, 0.05)
	room_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	room_env.ambient_light_color = Color(0.86, 0.82, 0.74)
	room_env.ambient_light_energy = 0.42
	room_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	room_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	room_env.tonemap_exposure = 1.05
	room_env.ssao_enabled = true
	room_env.ssao_radius = 0.8
	room_env.ssao_intensity = 1.6
	room_env.glow_enabled = true
	room_env.glow_intensity = 0.5
	room_env.glow_bloom = 0.02
	room_env.glow_hdr_threshold = 1.0

func _build_world() -> void:
	sky_void = SkyVoidScript.new()
	world_root.add_child(sky_void)
	sky_void.call("build", player, door_illusion_distance, mirror_reflection_strength)
	world_env.environment = sky_void.get("environment")
	passenger = PassengerCarScript.new()
	world_root.add_child(passenger)
	passenger.call("build")
	passenger.visible = false
	passenger.process_mode = Node.PROCESS_MODE_DISABLED # its colliders and EXIT trigger stay out of physics until the reveal

## The EXIT is the passenger car's sliding door; its trigger only counts once the illusion is gone and the doors are open.
func _build_exit() -> void:
	exit_trigger = passenger.get("exit_trigger") as Area3D

func _post_build() -> void:
	fx = ShatterFxScript.new()
	add_child(fx)
	fx.call("setup", self, rumble_duration)
	sky_void.call("setup_reflection")
	_refl_key = _reflection_key()
	wobble = get_node_or_null("TrainCarWobble")
	if wobble != null:
		for k in ["sway_intensity", "rail_bump_strength"]:
			_wobble_base[k] = float(wobble.get(k))
	_set_wobble(VOID_WOBBLE)
	if player != null:
		_last_z = player.global_position.z
		_set_camera(0.0, -8.0) # level enough to see the door and the mirror at the start
	_gfx_void()

## No chest out in the void: it appears in the passenger car once the illusion is gone.
func _spawn_hidden_chest() -> void:
	pass

func _set_wobble(amount: float) -> void:
	if wobble == null:
		return
	for k in _wobble_base:
		wobble.set(k, float(_wobble_base[k]) * amount)

func _set_camera(yaw: float, pitch_deg: float) -> void:
	var pivot := player.get("camera_pivot") as Node3D
	if pivot != null:
		pivot.rotation.y = yaw
		pivot.rotation.x = deg_to_rad(pitch_deg)

# ---------------------------------------------------------------- per frame

func _process_car(delta: float) -> void:
	match _phase:
		Phase.VOID:
			sky_void.call("follow", delta)
			_track_walk()
			_refresh_reflection(delta)
		Phase.RUMBLE:
			sky_void.call("follow", delta)
			_refresh_reflection(delta)
			_rumble_t += delta
			var k := clampf(_rumble_t / maxf(rumble_duration, 0.05), 0.0, 1.0)
			var stress := pow(k, 1.35)
			sky_void.call("set_stress", stress)
			fx.call("set_stress", stress)
			_set_wobble(lerpf(VOID_WOBBLE, RUMBLE_WOBBLE, stress))
			if k >= 1.0:
				_shatter()

## After a good walk toward a door that never comes closer, a hint.
func _track_walk() -> void:
	var z := player.global_position.z
	_walked += absf(z - _last_z)
	_last_z = z
	if not _hinted and _walked > 22.0 and _attacks == 0:
		_hinted = true
		_set_prompt("IT NEVER GETS ANY CLOSER // STRIKE THE ILLUSION")

## Rebuilds Space Nomad's reflection when the equipped blade or character changes.
func _reflection_key() -> String:
	var vis := player.get_node_or_null("Visual") if player != null else null
	if vis == null:
		return ""
	return "%s|%d" % [str(player.get("equipped_weapon_id")), vis.find_children("*", "MeshInstance3D", true, false).size()]

func _refresh_reflection(delta: float) -> void:
	_refl_check -= delta
	if _refl_check > 0.0:
		return
	_refl_check = 0.5
	var key := _reflection_key()
	if key != _refl_key:
		_refl_key = key
		var old = sky_void.call("reflection_node")
		if old != null and is_instance_valid(old):
			old.free()
		sky_void.call("setup_reflection")

# ---------------------------------------------------------------- striking the illusion

## Minimum seconds between two archetype-weapon attacks that each count as a glass strike.
@export_range(0.05, 2.0, 0.01) var archetype_glass_hit_gap: float = 0.3
var _next_archetype_glass_msec: int = 0
const WeaponArchetypeCombat := preload("res://scripts/weapon_archetype_combat.gd")

func _try_slash() -> void:
	var before := next_slash_time_msec
	super._try_slash()
	if next_slash_time_msec != before and _phase == Phase.VOID:
		_pending_glass_hits += 1
	elif _phase == Phase.VOID and not WeaponArchetypeCombat.equipped_archetype().is_empty():
		# Any archetype weapon (melee, thrown, ranged) cracks the glass too; it handled its own attack above.
		var now := Time.get_ticks_msec()
		if now >= _next_archetype_glass_msec and bool(player.get("controls_enabled")) and not bool(player.get("inventory_open")):
			_next_archetype_glass_msec = now + int(archetype_glass_hit_gap * 1000.0)
			_strike_glass()

func _resolve_slash_hits() -> void:
	if _pending_glass_hits > 0 and is_inside_tree():
		_pending_glass_hits -= 1
		if _phase == Phase.VOID:
			_strike_glass()
	super._resolve_slash_hits()

func _strike_glass() -> void:
	_attacks += 1
	fx.call("add_impact", _attacks, shatter_attacks_required, shatter_sfx_volume)
	BladeSfx.play_hit_marker(self)
	if hit_tween != null and hit_tween.is_valid():
		hit_tween.kill()
	Elements.sync_hit_marker(hit_label)
	hit_label.modulate.a = 1.0
	hit_tween = create_tween()
	hit_tween.tween_property(hit_label, "modulate:a", 0.0, 0.3).set_delay(0.1)
	if _attacks == 1:
		_set_prompt("KEEP STRIKING")
	_update_counter()
	if _attacks >= shatter_attacks_required:
		_begin_rumble()

func _begin_rumble() -> void:
	if _phase != Phase.VOID:
		return
	_phase = Phase.RUMBLE
	_rumble_t = 0.0
	fx.call("prepare_shards", glass_shard_count)
	var cam := player.get_viewport().get_camera_3d() if player != null else null
	fx.call("start_rumble", cam, shatter_sfx_volume)
	_set_prompt("")
	_update_counter()

func _shatter() -> void:
	if _phase != Phase.RUMBLE:
		return
	_phase = Phase.SHATTER
	var tex: Texture2D = await fx.call("capture_view")
	if not is_inside_tree():
		return
	_swap_to_room()
	fx.call("shatter", tex, glass_shard_gravity, shatter_sfx_volume)
	fx.call("rain_glass", world_root, Vector3(0.0, 0.0, PassengerCarScript.START.z - 5.5), Vector2(1.9, 6.5), 2.9, glass_shard_count, glass_shard_gravity)
	await get_tree().create_timer(1.2).timeout
	if not is_inside_tree():
		return
	_phase = Phase.ROOM
	_unlock_exit()

## Under the falling shards: the void goes, the passenger car is switched on and Space Nomad stands in its aisle facing the EXIT.
func _swap_to_room() -> void:
	sky_void.queue_free()
	sky_void = null
	passenger.process_mode = Node.PROCESS_MODE_INHERIT
	passenger.visible = true
	world_env.environment = room_env
	_gfx_room()
	_set_wobble(1.0)
	if player != null:
		player.global_position = PassengerCarScript.START
		player.velocity = Vector3.ZERO
		_set_camera(0.0, -10.0)
		if player.has_method("face_camera_forward"):
			player.call("face_camera_forward")
	HiddenChest.spawn(self, Vector3(1.5, 0.0, -13.4), PI, Rect2(0.95, -14.4, 1.0, 1.8))
	_update_counter()

# ---------------------------------------------------------------- EXIT

## Normal unlock once the car is revealed (the doors slide open). Before that it does nothing: only 10 attacks break the illusion.
func _unlock_exit() -> void:
	if _phase != Phase.ROOM or not exit_locked:
		return
	super._unlock_exit()
	passenger.call("open_exit_door")
	_set_prompt("WALK THROUGH THE EXIT")

# ---------------------------------------------------------------- Graphics Pass (visual only)

@export_group("Graphics Pass")
## Master switch for every Graphics Pass layer in this car (0 tier = off as well).
@export var graphics_pass_enabled: bool = true
## 0 off, 1 low, 2 medium, 3 high.
@export_range(0, 3) var graphics_quality_tier: int = 2
## Strength of the per-car colour grade (cold glass-blue void, warm night carriage).
@export_range(0.0, 1.0, 0.05) var color_grade_strength: float = 0.7
## Multiplier for the sun light shafts in the void.
@export_range(0.0, 1.5, 0.05) var god_ray_strength: float = 0.6
## Multiplier for the glow lights cast by the neon door, EXIT sign and floor strips.
@export_range(0.0, 2.0, 0.05) var emissive_fake_light_strength: float = 0.5
## Multiplier for the dust / glass-mote particle layers.
@export_range(0.0, 3.0, 0.05) var ambient_particle_amount: float = 1.0
## Multiplier for the floor litter in the carriage.
@export_range(0.0, 3.0, 0.05) var procedural_detail_density: float = 1.0
## Haze in the glass void (volumetric fog, Forward+ only). Kept thin so the door stays clear at its fixed distance.
@export_range(0.0, 0.03, 0.0005) var void_fog_density: float = 0.0012
## Haze in the carriage (volumetric fog, Forward+ only): lamp cones and window light.
@export_range(0.0, 0.05, 0.0005) var room_fog_density: float = 0.011
## Seed for the litter and door detail.
@export var procedural_seed: int = 1337

var _gfx_void_motes: Node = null

func _gfx_void() -> void:
	var c := GKit.cfg(self)
	if not GKit.enabled(c) or sky_void == null:
		return
	var env := sky_void.get("environment") as Environment
	var sun := sky_void.get("sun") as DirectionalLight3D
	if env != null and GKit.SDK.forward_plus() and void_fog_density > 0.0:
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = void_fog_density
		env.volumetric_fog_albedo = Color(0.78, 0.9, 1.0)
		env.volumetric_fog_anisotropy = 0.55
		env.volumetric_fog_length = 70.0
		env.volumetric_fog_ambient_inject = 0.0
	var msun := sky_void.get("mirror_sun") as DirectionalLight3D
	if msun != null:
		msun.light_volumetric_fog_energy = 0.0 # the reflected sun only lights the mirrored copies
	GKit.apply_world(self, c, env, sun, {
		"brightness": 0.96, "contrast": 1.12, "saturation": 1.3,
		"shadow": Color(0.84, 0.94, 1.1), "high": Color(1.04, 1.0, 0.95),
		"glow_cap": 6.0, "god_ray": 1.5, "fog_mul": 1.0})
	# The door (and its mirrored copy): weathered steel, chipped paint, grooves with grime.
	var k := GKit.make_sdk(self, c)
	for door_name in ["door", "door_mirror"]:
		var d := sky_void.get(door_name) as Node3D
		if d == null:
			continue
		var n := 0
		for mi in d.find_children("*", "MeshInstance3D", true, false):
			var m := (mi as MeshInstance3D).material_override as StandardMaterial3D
			if m == null or m.has_meta("sdk_done") or m.emission_enabled:
				continue
			n += 1
			if m.metallic > 0.4:
				GKit._pbr_apply(k, m, "rust_metal", {"uv": 1.1, "alb": 0.35, "ao": 0.0, "chip": 0.04, "rough": maxf(m.roughness, 0.5), "rvar": 0.8, "bump": 0.6})
			else:
				GKit._pbr_apply(k, m, "painted_metal", {"uv": 1.5, "alb": 0.3, "bump": 0.3, "ao": 0.0})
	# Neon ring light on the glass lane and the haze round the door.
	var door := sky_void.get("door") as Node3D
	if door != null:
		var gl := GKit.fake_glow(door, c, Vector3(0.0, 1.9, 2.6), Color(1.0, 0.42, 0.88), 1.0, 7.0, 0.35)
		if gl != null:
			gl.light_cull_mask = 0xFFFFF & ~2 # not the mirrored copies (render layer 2)
		var gg := GKit.fake_glow(door, c, Vector3(0.0, 1.0, 2.2), Color(0.4, 1.0, 0.5), 0.4, 4.0, 0.0)
		if gg != null:
			gg.light_cull_mask = 0xFFFFF & ~2
	# Drifting glass motes round Space Nomad: low alpha, so they never hide the door or a hit marker.
	var motes := GKit.ambient_particles(player, c, {"name": "GPGlassMotes", "amount": 160, "extents": Vector3(9.0, 2.5, 9.0),
		"size": 0.05, "lifetime": 9.0, "color": Color(0.82, 0.94, 1.0, 0.55), "additive": true,
		"velocity": Vector3(0.03, 0.05, 0.0), "turbulence": 0.5, "range": 45.0})
	_gfx_void_motes = motes

func _gfx_room() -> void:
	var c := GKit.cfg(self)
	if _gfx_void_motes != null and is_instance_valid(_gfx_void_motes):
		_gfx_void_motes.queue_free()
		_gfx_void_motes = null
	if not GKit.enabled(c) or passenger == null:
		return
	if GKit.SDK.forward_plus() and room_fog_density > 0.0:
		room_env.volumetric_fog_enabled = true
		room_env.volumetric_fog_density = room_fog_density
		room_env.volumetric_fog_albedo = Color(0.85, 0.84, 0.8)
		room_env.volumetric_fog_anisotropy = 0.35
		room_env.volumetric_fog_length = 36.0
		room_env.volumetric_fog_ambient_inject = 0.3
	GKit.apply_world(self, c, room_env, null, {
		"brightness": 1.0, "contrast": 1.08, "saturation": 0.96,
		"shadow": Color(0.82, 0.93, 1.12), "high": Color(1.07, 1.0, 0.9),
		"glow_cap": 5.0, "fog_mul": 1.0, "fog_emission": Color(0.05, 0.07, 0.09), "fog_emission_energy": 0.35})
	# Surfaces: plaster walls, scuffed rubber floor, brushed aisle, painted plastic, worn fabric.
	var k := GKit.make_sdk(self, c)
	var mats := {
		"m_wall": ["painted_metal", {"freq": 0.025, "type": "simplex", "uv": 0.7, "alb": 0.35, "chip": 0.0, "bump": 0.35, "rough": 0.74, "rvar": 0.5, "rim": 0.2}],
		"m_wall_dark": ["painted_metal", {"freq": 0.025, "type": "simplex", "uv": 0.7, "alb": 0.35, "chip": 0.0, "bump": 0.35, "rough": 0.78, "rim": 0.2}],
		"m_frame": ["painted_metal", {"uv": 1.5, "alb": 0.3, "bump": 0.3, "chip": 0.12}],
		"m_chrome": ["painted_metal", {"uv": 1.5, "alb": 0.1, "bump": 0.1, "chip": 0.0, "rough": 0.2, "rvar": 0.3}],
		"m_floor": ["painted_metal", {"freq": 0.06, "type": "cellular", "uv": 2.0, "alb": 0.5, "chip": 0.0, "bump": 0.5, "rough": 0.6, "rvar": 0.8, "rim": 0.1}],
		"m_aisle": ["painted_metal", {"freq": 0.04, "uv": 1.6, "alb": 0.4, "bump": 0.35, "chip": 0.06, "rough": 0.3, "rvar": 1.0}],
		"m_plastic": ["painted_metal", {"uv": 1.6, "alb": 0.3, "bump": 0.3, "chip": 0.06, "rough": 0.55}],
		"m_metal_dark": ["painted_metal", {"uv": 1.6, "alb": 0.3, "bump": 0.4, "chip": 0.1}],
		"m_fabric_a": ["enemy_cloth", {"uv": 6.0, "alb": 0.18, "bump": 0.5}],
		"m_fabric_b": ["enemy_cloth", {"uv": 6.0, "alb": 0.18, "bump": 0.5}],
		"m_strap": ["painted_metal", {"freq": 0.1, "uv": 3.0, "alb": 0.4, "bump": 0.8, "rough": 0.7}]}
	for key in mats:
		var m := passenger.get(key) as StandardMaterial3D
		if m != null:
			var ov: Dictionary = mats[key][1]
			ov["ao"] = 0.0 # the real SSAO does the cavities; the cellular AO texture reads as cobbles on flat plaster (0 = no AO texture)
			GKit._pbr_apply(k, m, str(mats[key][0]), ov)
	_gfx_dress_rest(passenger, k) # luggage, vents, door leaves, posters: same tame recipe
	room_env.glow_intensity = minf(room_env.glow_intensity, 0.5)
	room_env.glow_hdr_threshold = maxf(room_env.glow_hdr_threshold, 1.3)
	# A few key lamps cast real shadows (seat backs, racks); the rest stay shadowless.
	var lamps: Array = []
	for l in passenger.find_children("*", "OmniLight3D", true, false):
		if absf((l as Node3D).position.y - 2.75) < 0.01:
			lamps.append(l)
	for i in lamps.size():
		(lamps[i] as OmniLight3D).shadow_enabled = GKit.enabled(c) and int(c["graphics_quality_tier"]) >= 2 and i % 2 == 0 and i < 8
		(lamps[i] as OmniLight3D).shadow_bias = 0.08
	GKit.cap_shadowed_lights(c, passenger)
	# Emissive neon strips and the EXIT sign light the floor and doors around them.
	var zs := [-11.0, -5.5, 0.0, 5.5, 11.0]
	for z in zs:
		GKit.fake_glow(passenger, c, Vector3(-0.97, 0.45, z), Color(0.2, 0.95, 1.0), 0.3, 2.4, 0.0)
		GKit.fake_glow(passenger, c, Vector3(0.97, 0.45, z), Color(1.0, 0.3, 0.9), 0.3, 2.4, 0.0)
	GKit.fake_glow(passenger, c, Vector3(0.0, PassengerCarScript.DOOR_H + 0.1, PassengerCarScript.FRONT + 0.9), Color(0.3, 1.0, 0.45), 0.9, 3.2, 0.5)
	# Dust in the lamp light.
	GKit.ambient_particles(player, c, {"name": "GPCarriageDust", "amount": 110, "extents": Vector3(2.0, 1.4, 6.0),
		"size": 0.035, "lifetime": 10.0, "color": Color(1.0, 0.95, 0.85, 0.4), "additive": true,
		"velocity": Vector3(0.0, 0.012, -0.04), "turbulence": 0.3, "range": 22.0})
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_inside_tree() or passenger == null:
		return
	_gfx_litter(c)

## Gives every remaining lit, opaque, non-emissive StandardMaterial3D below `root` a restrained steel / plastic PBR layer.
func _gfx_dress_rest(root: Node, k: RefCounted, max_materials: int = 60) -> void:
	var done := 0
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var node := mi as MeshInstance3D
		var m := node.material_override as StandardMaterial3D
		if m == null or m.has_meta("sdk_done") or m.emission_enabled or m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED \
				or m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
			continue
		GKit._pbr_apply(k, m, "painted_metal", {"uv": 1.8, "alb": 0.3, "bump": 0.35, "chip": 0.08, "ao": 0.0})
		done += 1
		if done >= max_materials:
			return

## Crumpled paper and paper cups on the carriage floor (one MultiMesh each, sitting on the real floor collider).
func _gfx_litter(c: Dictionary) -> void:
	var k := GKit.make_sdk(self, c)
	var keep_clear := func(lp: Vector3) -> bool:
		return lp.z > PassengerCarScript.FRONT + 2.2 and lp.z < PassengerCarScript.REAR - 1.2 \
			and Vector2(lp.x - 1.5, lp.z + 13.4).length() > 1.4
	var paper := StandardMaterial3D.new()
	paper.albedo_color = Color(0.86, 0.85, 0.8)
	paper.roughness = 0.9
	GKit._pbr_apply(k, paper, "stone", {"freq": 0.4, "bump": 1.6, "rough": 0.9})
	var ball := GKit.blob_mesh(procedural_seed + 3, 0.045, 0.45, 0.8, 6, 8)
	var area := Rect2(-2.0, PassengerCarScript.FRONT + 2.0, 4.0, PassengerCarScript.REAR - PassengerCarScript.FRONT - 3.0)
	var pm := GKit.scatter(passenger, c, ball, paper, area, 70, procedural_seed + 11, 1.0, 2.0, Vector2(0.7, 1.4), keep_clear)
	if pm != null:
		pm.name = "GPLitterPaper"
	var cup_mat := StandardMaterial3D.new()
	cup_mat.albedo_color = Color(0.92, 0.9, 0.86)
	cup_mat.roughness = 0.55
	GKit._pbr_apply(k, cup_mat, "painted_metal", {"bump": 0.2, "chip": 0.0, "rough": 0.55})
	var cup := CylinderMesh.new()
	cup.top_radius = 0.04
	cup.bottom_radius = 0.028
	cup.height = 0.1
	cup.radial_segments = 12
	cup.rings = 1
	var st := SurfaceTool.new()
	st.append_from(cup, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.05, 0.0))) # stands on the floor, not half in it
	var cup_up := st.commit()
	var cm := GKit.scatter(passenger, c, cup_up, cup_mat, area, 14, procedural_seed + 29, 1.0, 2.0, Vector2(0.9, 1.1), keep_clear, false, 0.0)
	if cm != null:
		cm.name = "GPLitterCups"
