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
