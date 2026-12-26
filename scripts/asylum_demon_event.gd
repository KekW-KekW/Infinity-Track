extends Node3D
## Undead Asylum return visit (scenes/asylum_return_car_1.tscn, the asylum_car_1.gd script with asylum_completed on): the
## UNDEAD DEMON fight (asylum_demon_boss_event), in two floors since the Dec 21 rework:
##   QUIET     The hall is silent and empty in the rain. Space Nomad walks in.
##   INTRO     Entrance cutscene (scripts/asylum_demon_cinematics.gd): pots rattle, a shadow crosses, the demon drops from
##             the roofline in front of Space Nomad, the floor cracks, nearby pots burst, the gate slams, name card.
##   FIGHT1    Phase 1 in the courtyard. Stone pillars stand in the yard: a WINGED LUNGE that runs into one smashes it and
##             stuns him. His HP stops at demon_phase2_hp_threshold.
##   CRACKING  Enraged, he roars, rushes to the middle of the weak flagstones and charges the greataxe overhead for
##             floor_rumble_duration while the floor rumbles (shake, dust, chips); the blow brings the floor down.
##   FALLING   The middle of the courtyard drops into the cells below (scripts/asylum_canal.gd) with both of them; the fall
##             is slowed to fall_watch_duration with the camera pulled back.
##   FIGHT     Phase 2, the raw fight in the cells: he tears a cell grille off and carries it as a shield (get round it or
##             break it), and at demon_dive_hp_threshold he flies up the shaft and dives: the screen brightens as he nears,
##             the vault round the shaft comes down, and the slam costs demon_dive_slam_damage unless Space Nomad is inside
##             an open cell.
## Beating him pays a Data Chip jackpot, drops his totem and raises the canal portcullis, the EXIT.
## Everything is in hall metres (the car scales the hall node by asylum_car_scale) except the boss, who lives in car space.

const Kit := preload("res://scripts/pirate_kit.gd")
const M := preload("res://scripts/asylum_materials.gd")
const Canal := preload("res://scripts/asylum_canal.gd")
const Court := preload("res://scripts/asylum_courtyard.gd")
const Cinematics := preload("res://scripts/asylum_demon_cinematics.gd")
const DemonScript := preload("res://scripts/asylum_demon_boss.gd")
const CheatState := preload("res://scripts/cheats.gd")
const PlayerHealth := preload("res://scripts/player_health.gd")
const DataChips := preload("res://scripts/data_chips.gd")

## The weakened middle of the courtyard (hall metres): clear of the fallen column, the stump and the rubble heaps.
const HOLE := Rect2(-4.0, -6.0, 8.8, 12.5)
const HOLE_CORNER := 1.2   # rounded corners of the hole
const SPAWN_Z := 22.4      # where Space Nomad starts (asylum_car_1 _post_build)
const BOSS_NAME := "UNDEAD DEMON"

enum Phase { QUIET, INTRO, FIGHT1, CRACKING, FALLING, LANDED, FIGHT, WON }

var car: Node3D
var hall: Node3D
var court: RefCounted
var canal: Canal
var canal_root: Node3D
var depth: float = 8.0
var trigger_distance: float = 19.0 # unused since Dec 21 (the floor breaks at half health now)
var demon_max_hp: float = 60.0
var demon_scale: float = 1.0
var demon_damage: float = 24.0
var chip_min: int = 15
var chip_max: int = 25
## Pushed in by the car (its "Return Visit" exports).
var rumble_duration: float = 2.6
var fall_watch_duration: float = 2.0
var prevent_escape: bool = true
var fall_camera_pullback: float = 1.6
## Copied onto the boss before he is built (see asylum_demon_boss.gd for what each does).
var boss_settings: Dictionary = {}
## Copied onto the staging node (asylum_demon_cinematics.gd TUNABLES) before it is set up.
var cinematic_settings: Dictionary = {}
var cin: Cinematics
var _struck: bool = false
var _shield_bar: ColorRect
var _shield_fill: ColorRect
var _cell_light_ids: Dictionary = {}

var phase: int = Phase.QUIET
var boss: Node3D
var boss_defeated: bool = false
var _t: float = 0.0
var _slab_root: Node3D
var _slab_meshes: Array[MeshInstance3D] = []
var _pieces: Array[Dictionary] = []
var _canal_torch_base: Array[float] = []
var _shake: float = 0.0
var _env: Environment
var _boss_bar: Control
var _bar_fill: ColorRect
var _bar_trail: ColorRect
var _bar_flash: ColorRect
var _bar_trail_tween: Tween
var _crack_dust: Array[CPUParticles3D] = []
var _player_gravity: float = -1.0
var _spring: SpringArm3D
var _spring_len: float = 0.0

# ---------------------------------------------------------------- build (called by the car)

## Before court.build(): flagstones over the hole go into their own kit so they can fall; the paving is otherwise unchanged.
func prepare_courtyard(courtyard: RefCounted) -> void:
	court = courtyard
	court.set("hole_test", _in_hole_shape)
	court.set("hole_kit", Kit.new())
	court.set("hole_area", HOLE)

## Slab centres inside the hole, with rounded corners (so the broken edge follows the slab joints, not a straight cut).
func _in_hole_shape(x: float, z: float) -> bool:
	var r := HOLE.grow(-0.35)
	var cx := clampf(x, r.position.x + HOLE_CORNER, r.end.x - HOLE_CORNER)
	var cz := clampf(z, r.position.y + HOLE_CORNER, r.end.y - HOLE_CORNER)
	return r.has_point(Vector2(x, z)) and Vector2(x - cx, z - cz).length() <= HOLE_CORNER

## After court.build(): the hole's flagstones as one mesh (swapped for loose slabs when they fall) and the canal below, hidden
## until the floor gives way.
func build_below(owner_car: Node3D, hall_node: Node3D) -> void:
	car = owner_car
	hall = hall_node
	_slab_root = Node3D.new()
	_slab_root.name = "WeakFlagstones"
	hall.add_child(_slab_root)
	var hk: Kit = court.get("hole_kit")
	_slab_meshes = hk.commit(_slab_root, false, "WeakSlab")
	canal_root = Node3D.new()
	canal_root.name = "CanalVault"
	canal_root.visible = false
	hall.add_child(canal_root)
	canal = Canal.new()
	canal.build_canal(owner_car, canal_root, depth, HOLE)
	for l in canal.torches:
		_canal_torch_base.append(l.light_energy)
	for w in car.find_children("*", "WorldEnvironment", false, false):
		_env = (w as WorldEnvironment).environment
	for i in canal.torches.size():
		if canal.cell_lights.has(canal.torches[i]):
			_cell_light_ids[i] = true
	_prepare_boss()
	cin = Cinematics.new()
	cin.name = "DemonCinematics"
	for key: String in cinematic_settings:
		cin.set(key, cinematic_settings[key])
	add_child(cin)
	cin.setup(self, car, hall, court, canal, HOLE)
	var s := _s()
	var pl: Array = []
	for d: Dictionary in cin.pillars:
		pl.append({"pos": _hp(d.pos as Vector3), "r": cin.pillar_radius * 1.2 * s, "alive": true})
	boss.set("pillars", pl)
	_use_courtyard_arena()

func _hp(p: Vector3) -> Vector3:
	return car.to_local(hall.to_global(p))

func _s() -> float:
	return hall.scale.x

## Car-space floor height of the canal.
func canal_floor_y() -> float:
	return _hp(Vector3(0.0, canal.fy, 0.0)).y

## EXIT trigger / blocker spots at the portcullis (car space).
func exit_trigger_pos() -> Vector3:
	return _hp(canal.exit_trigger_pos())

func gate_pos() -> Vector3:
	return _hp(Vector3(0.0, canal.fy, Canal.CZ_N - 0.5))

# ---------------------------------------------------------------- the demon (built now, out of sight)

func _prepare_boss() -> void:
	boss = DemonScript.new()
	boss.name = "boss_undead_demon"
	boss.set("player", car.get("player"))
	boss.set("max_hp", demon_max_hp)
	boss.set("damage", demon_damage)
	boss.set("boss_scale", demon_scale)
	for k: String in boss_settings:
		boss.set(k, boss_settings[k])
	boss.set("fight_phase", 1)
	boss.set("dive_safe_check", Callable(self, "_player_sheltered"))
	boss.position = Vector3(0.0, 80.0, 0.0)
	car.add_child(boss)
	boss.connect("defeated", _on_boss_defeated)
	boss.connect("hit_player", _on_boss_hit_player)
	boss.connect("slam_hit_player", _on_boss_slam_hit)
	boss.connect("hp_changed", _on_boss_hp_changed)
	boss.connect("attack_started", _on_boss_attack_started)
	boss.connect("landed", _on_boss_landed)
	boss.connect("shake", _add_shake)
	boss.connect("touched_down", _on_boss_touched_down)
	boss.connect("half_health", _on_half_health)
	boss.connect("pillar_smashed", _on_pillar_smashed)
	boss.connect("rip_grab", _on_rip_grab)
	boss.connect("shield_changed", _on_shield_changed)
	boss.connect("dive_landed", _on_dive_landed)

## Phase 1: the open flagstones of the courtyard, between the arcades, the terrace steps and the landing steps.
func _use_courtyard_arena() -> void:
	var s := _s()
	var reach := 1.0 * demon_scale
	var a := _hp(Vector3(-(Court.CX - 1.3), 0.0, Court.TER_Z0 + 1.2))
	var b := _hp(Vector3(Court.CX - 1.3, 0.0, Court.LAND_RAMP_Z0 - 0.6))
	var obs: Array = []
	for o: Vector3 in court.get("obstacles"):
		if absf(o.x) < 1.0e4:
			obs.append([_hp(Vector3(o.x, 0.0, o.y)), o.z * s])
	var h0 := _hp(Vector3(HOLE.position.x, -0.6, HOLE.position.y))
	var h1 := _hp(Vector3(HOLE.end.x, -0.6, HOLE.end.y))
	boss.call("set_arena", Rect2(a.x + reach, a.z + reach, (b.x - a.x) - reach * 2.0, (b.z - a.z) - reach * 2.0), _hp(Vector3.ZERO).y, obs,
		Rect2(minf(h0.x, h1.x), minf(h0.z, h1.z), absf(h1.x - h0.x), absf(h1.z - h0.z)), h0.y)

## Phase 2: the central walk of the cells, between the water channels, where the vault is high enough for his horns.
func _use_canal_arena() -> void:
	var s := _s()
	var reach := 1.0 * demon_scale
	var a := _hp(Vector3(-Canal.CH_IN + 0.3, canal.fy, Canal.CZ_N + 2.0))
	var b := _hp(Vector3(Canal.CH_IN - 0.3, canal.fy, Canal.CZ_S - 2.0))
	var obs: Array = []
	for o: Vector3 in canal.obstacles:
		obs.append([_hp(Vector3(o.x, canal.fy, o.y)), o.z * s])
	# The shaft he leaves and comes back through on the sky dive (car space), and the height just under the courtyard floor.
	var h0 := _hp(Vector3(HOLE.position.x, -0.6, HOLE.position.y))
	var h1 := _hp(Vector3(HOLE.end.x, -0.6, HOLE.end.y))
	boss.call("set_arena", Rect2(a.x + reach, a.z + reach, (b.x - a.x) - reach * 2.0, (b.z - a.z) - reach * 2.0), canal_floor_y(), obs,
		Rect2(minf(h0.x, h1.x), minf(h0.z, h1.z), absf(h1.x - h0.x), absf(h1.z - h0.z)), h0.y)

# ---------------------------------------------------------------- per frame (called by the car)

func process_event(delta: float) -> void:
	var player := car.get("player") as CharacterBody3D
	if player == null:
		return
	_t += delta
	_update_shake(delta, player)
	_update_pieces(delta)
	if canal_root.visible:
		var pt: float = car.get("pulse_time")
		# While he is in the sky the candles in the open cells burn up: that is where to be when he lands.
		var cell_glow := 1.0
		if boss != null and is_instance_valid(boss) and bool(boss.call("in_sky")):
			cell_glow = 3.0 + 0.8 * sin(pt * 9.0)
		for i in canal.torches.size():
			var l := canal.torches[i]
			if is_instance_valid(l):
				l.light_energy = _canal_torch_base[i] * (0.84 + 0.11 * sin(pt * 7.9 + i * 1.3) + 0.06 * sin(pt * 19.0 + i * 2.3)) * (cell_glow if _cell_light_ids.has(i) else 1.0)
		for wi in canal.water_mats.size():
			canal.water_mats[wi].uv1_offset = Vector3(0.0, pt * 0.018 * (1.0 if wi == 0 else 0.8), 0.0)
	var p := hall.to_local(player.global_position)
	match phase:
		Phase.QUIET:
			if p.z <= SPAWN_Z - cin.intro_trigger_distance:
				phase = Phase.INTRO
				_t = 0.0
				if _boss_bar == null:
					_build_boss_bar() # the car builds its HUD after the world, so the bar is made here
					_on_boss_hp_changed(float(boss.get("hp")), float(boss.get("max_hp")))
				car.call("_set_prompt", "")
				car.call("_update_counter")
				cin.start_intro()
		Phase.CRACKING:
			if _struck:
				if prevent_escape:
					_hold_on_weak_floor(player, p)
				_update_cracking(delta)
		Phase.FALLING:
			if player.is_on_floor() and p.y < canal.fy + 1.0:
				_on_player_landed(player)
		Phase.LANDED:
			if _t >= 0.3:
				phase = Phase.FIGHT
				_queue_grille_rip()

# ---------------------------------------------------------------- phase 1: the entrance and the courtyard fight

## The staging's cue: he drops from `from` onto `land` (hall metres) in the courtyard.
func drop_boss_into_courtyard(from: Vector3, land: Vector3) -> void:
	boss.call("drop_in", _hp(from), _hp(land))
	BossMusic.play()
	car.call("_update_counter")

func _on_boss_touched_down() -> void:
	cin.on_touchdown()

## The entrance is over (played out, or skipped): the fight is on.
func intro_finished() -> void:
	if phase == Phase.INTRO:
		phase = Phase.FIGHT1
		car.call("_update_counter")

func _on_pillar_smashed(i: int) -> void:
	var dir: Vector3 = boss.get("_lunge_dir")
	cin.smash_pillar(i, dir)

# ---------------------------------------------------------------- half health: he breaks the floor

func _on_half_health() -> void:
	if phase != Phase.FIGHT1 and phase != Phase.INTRO:
		return
	phase = Phase.CRACKING
	_struck = false
	_t = 0.0
	cin.start_floor_break(Vector3(HOLE.get_center().x, 0.0, HOLE.get_center().y))

## Space Nomad is put on the weak flagstones, a few strides from the middle where he will strike (done on a camera cut).
func place_player_on_weak_floor() -> void:
	var player := car.get("player") as CharacterBody3D
	if player == null:
		return
	var p := hall.to_local(player.global_position)
	var c := HOLE.get_center()
	if HOLE.grow(-1.5).has_point(Vector2(p.x, p.z)) and Vector2(p.x - c.x, p.z - c.y).length() > 3.6:
		return
	var side := 1.0 if p.z >= c.y else -1.0
	player.global_position = hall.to_global(Vector3(c.x + clampf(p.x - c.x, -2.2, 2.2), 0.06, c.y + side * 4.3))
	player.velocity = Vector3.ZERO

## The greataxe has bitten into the flagstones: the rumble starts.
func strike_floor() -> void:
	if phase != Phase.CRACKING or _struck:
		return
	_struck = true
	_start_cracking()

## The floor-break cutscene has let go. If it was skipped (or is switched off) before the floor went, it goes now.
func finish_floor_break() -> void:
	if phase != Phase.CRACKING:
		return
	place_player_on_weak_floor()
	if boss != null and is_instance_valid(boss):
		var c := _hp(Vector3(HOLE.get_center().x, 0.0, HOLE.get_center().y))
		boss.position = Vector3(c.x, boss.position.y, c.z)
		boss.set("enraged", true)
	_struck = true
	_collapse()

## He goes down with the floor: onto the far half of the heap from Space Nomad.
func _send_boss_below() -> void:
	if boss == null or not is_instance_valid(boss) or not bool(boss.get("alive")):
		return
	var player := car.get("player") as Node3D
	var pp := hall.to_local(player.global_position)
	boss.call("begin_phase2")
	_use_canal_arena()
	var land_z := HOLE.position.y + 2.0 if pp.z > HOLE.get_center().y else HOLE.end.y - 2.0
	var land := Vector3(HOLE.get_center().x, canal.fy, land_z)
	boss.call("drop_in", boss.position, _hp(land))

# ---------------------------------------------------------------- phase 2: the grille shield and the sky dive

func _queue_grille_rip() -> void:
	if boss == null or not is_instance_valid(boss) or not bool(boss.get("alive")):
		return
	var zc := Canal.bay_z(Canal.RIP_BAY)
	var stand := Vector3(Canal.RIP_SIDE * (Canal.CW - 2.2 * demon_scale), canal.fy, zc)
	var look := Vector3(Canal.RIP_SIDE * (Canal.CW + 0.3), canal.fy, zc)
	boss.call("queue_rip", _hp(stand), _hp(look))

## His hand is on the grille: it comes off its hinges into his grip, and that cell stands open from now on.
func _on_rip_grab() -> void:
	var key := Canal.cell_key(Canal.RIP_SIDE, Canal.RIP_BAY)
	var node := canal.cell_grilles.get(key) as Node3D
	if node == null or not is_instance_valid(node):
		return
	canal.cell_grilles.erase(key)
	var blocker := canal.cell_blockers.get(key) as Node
	if blocker != null and is_instance_valid(blocker):
		blocker.queue_free()
	canal.cell_blockers.erase(key)
	var zc := Canal.bay_z(Canal.RIP_BAY)
	canal.open_cells.append(Vector3(Canal.RIP_SIDE, zc, Canal.RIP_BAY))
	_dust(Vector3(Canal.RIP_SIDE * (Canal.CW + 0.2), canal.fy + 1.6, zc), 40, 0.9, 3.5, 1.2, Color(0.6, 0.56, 0.5, 0.45), 1.4)
	_chips(Vector3(Canal.RIP_SIDE * (Canal.CW - 0.2), canal.fy, zc), 22)
	boss.call("take_shield", node)

func _on_shield_changed(hp: float, max_hp: float) -> void:
	if _shield_bar == null:
		return
	_shield_bar.visible = hp > 0.0
	_shield_fill.anchor_right = clampf(hp / maxf(max_hp, 0.01), 0.0, 1.0)

## True while Space Nomad stands inside an open cell (the only shelter from the sky dive).
func _player_sheltered() -> bool:
	var player := car.get("player") as Node3D
	if player == null or canal == null:
		return false
	var p := hall.to_local(player.global_position)
	return p.y < canal.fy + 3.0 and canal.in_open_cell(p.x, p.z)

## The dive has hit the floor of the cells (`at` in car space).
func _on_dive_landed(at: Vector3) -> void:
	cin.on_dive_landed(hall.to_local(car.to_global(at)))
	_add_shake(1.0)
	# The blast guts half the torches and lets more daylight down the widened shaft.
	for i in _canal_torch_base.size():
		if i % 2 == 1 and not _cell_light_ids.has(i):
			_canal_torch_base[i] *= 0.25
	if _env != null:
		create_tween().tween_property(_env, "ambient_light_energy", 0.2, 1.5)

# ---------------------------------------------------------------- the floor gives way

func _start_cracking() -> void:
	phase = Phase.CRACKING
	_t = 0.0
	car.call("_set_prompt", "THE FLOOR IS GIVING WAY")
	_add_shake(0.35)
	_sfx_accent("groan", Vector3(HOLE.get_center().x, 0.0, HOLE.get_center().y), 6.0)
	_sfx_accent("stone_echo", Vector3(HOLE.get_center().x, 0.0, HOLE.get_center().y), 4.0)
	# Dust spurting from the joints across the weak section.
	var rects: Array[Rect2] = court.get("hole_slabs")
	for i in maxi(6, int(rumble_duration * 3.0) + 2):
		if rects.is_empty():
			break
		var r: Rect2 = rects[randi() % rects.size()]
		var d := _dust(Vector3(r.position.x, 0.02, r.position.y), 22, 0.4, 2.0, 0.9, Color(0.66, 0.62, 0.56, 0.3), 0.9)
		d.emitting = false
		_crack_dust.append(d)
	_rumble_telegraph()

## boss_effect_telegraphs (Dec 16): rubble and grit sift down from the vaulting and the weak slabs shudder
## for the whole rumble and fall, so the collapse reads as coming before the floor goes.
func _rumble_telegraph() -> void:
	if boss != null and is_instance_valid(boss) and not bool(boss.get("telegraph_effects_enabled")):
		return
	var fx := DemonScript.BossEffectTelegraphs.new()
	add_child(fx)
	fx.camera_tremor_enabled = false # the event already shakes the camera
	fx.setup("earth", true, float(boss.get("telegraph_effect_intensity")) if boss != null and is_instance_valid(boss) else 1.0)
	var c := hall.to_global(Vector3(HOLE.get_center().x, 0.0, HOLE.get_center().y))
	fx.falling_debris(c, HOLE.size.x * 0.45 * _s(), 9.0, rumble_duration + fall_watch_duration, "earth")
	fx.ground_tremor(c, HOLE.size.y * 0.45 * _s(), rumble_duration, "earth", c.y)
	get_tree().create_timer(rumble_duration + fall_watch_duration + 4.0).timeout.connect(fx.queue_free)

## prevent_escape_during_rumble: while the floor rumbles Space Nomad can't step back off the breaking section (or roll out).
func _hold_on_weak_floor(player: CharacterBody3D, p: Vector3) -> void:
	var r := HOLE.grow(-1.0)
	var c := Vector3(clampf(p.x, r.position.x, r.end.x), p.y, clampf(p.z, r.position.y, r.end.y))
	if c.is_equal_approx(p):
		return
	player.global_position = hall.to_global(c)
	var out := hall.global_basis * (p - c)
	out.y = 0.0
	if out.length_squared() > 0.0001:
		var n := out.normalized()
		var v := player.velocity
		var along := v.dot(n)
		if along > 0.0:
			player.velocity = v - n * along

func _update_cracking(delta: float) -> void:
	var f := clampf(_t / maxf(rumble_duration, 0.1), 0.0, 1.0)
	_add_shake(0.25 + 0.55 * f)
	# The weak slabs judder and settle a little more each beat.
	_slab_root.position = Vector3(randf_range(-1.0, 1.0) * 0.012 * f, -0.05 * f + randf_range(-0.01, 0.01), randf_range(-1.0, 1.0) * 0.012 * f)
	var beat := int(_t * 3.0) != int((_t - delta) * 3.0)
	if beat:
		var at := Vector3(HOLE.get_center().x + randf_range(-3.0, 3.0), 0.0, HOLE.get_center().y + randf_range(-4.0, 4.0))
		_sfx_accent("debris", at, 2.0 + 4.0 * f)
		if not _crack_dust.is_empty():
			var d: CPUParticles3D = _crack_dust.pop_back()
			d.restart()
			d.emitting = true
		_chips(at, int(6 + 10 * f))
	# Heavy stone cracks, closer together as it gets worse.
	if int(_t * (1.5 + 3.0 * f)) != int((_t - delta) * (1.5 + 3.0 * f)):
		var at2 := Vector3(HOLE.get_center().x + randf_range(-3.5, 3.5), 0.0, HOLE.get_center().y + randf_range(-5.0, 5.0))
		_sfx_accent("stone_echo", at2, 1.0 + 5.0 * f)
		_sfx_accent("groan", at2, -2.0 + 6.0 * f)
		_dust(at2 + Vector3(0.0, 0.02, 0.0), 10, 0.5, 1.6, 0.7, Color(0.62, 0.58, 0.52, 0.35), 0.8)
	if _t >= rumble_duration + (1.5 if cin != null and cin.active else 0.0): # in the cutscene the axe blow sets it off
		_collapse()

func _collapse() -> void:
	phase = Phase.FALLING
	_t = 0.0
	canal_root.visible = true
	canal.shaft.visible = true
	canal.shaft_dust.emitting = true
	_open_floor()
	_drop_slabs()
	_add_shake(1.0)
	car.call("_set_prompt", "")
	cin.on_collapse()
	_send_boss_below()
	_start_fall_watch()
	var c := Vector3(HOLE.get_center().x, 0.0, HOLE.get_center().y)
	_sfx_accent("debris", c, 8.0)
	_sfx_accent("stone_echo", c, 6.0)
	_dust(c + Vector3(0.0, -0.8, 0.0), 50, 3.0, 4.0, 2.0, Color(0.6, 0.57, 0.52, 0.28), 1.8)

## The courtyard floor collider is one big slab: swap it for four around the hole, plus the flagstones that still overhang the edge.
func _open_floor() -> void:
	var gs: CollisionShape3D = court.get("ground_shape")
	var under: MeshInstance3D = court.get("ground_under")
	var solids := gs.get_parent() as Node3D
	var full := (gs.shape as BoxShape3D).size
	var c := gs.position
	var x0 := c.x - full.x * 0.5
	var x1 := c.x + full.x * 0.5
	var z0 := c.z - full.z * 0.5
	var z1 := c.z + full.z * 0.5
	var h := HOLE
	var parts := [Rect2(x0, z0, x1 - x0, h.position.y - z0), Rect2(x0, h.end.y, x1 - x0, z1 - h.end.y),
		Rect2(x0, h.position.y, h.position.x - x0, h.size.y), Rect2(h.end.x, h.position.y, x1 - h.end.x, h.size.y)]
	for r: Rect2 in parts:
		_floor_box(solids, Vector3(r.get_center().x, c.y, r.get_center().y), Vector3(r.size.x, full.y, r.size.y))
	for r: Rect2 in court.get("rim_slabs"):
		var cut := r.intersection(h)
		if cut.size.x > 0.05 and cut.size.y > 0.05:
			_floor_box(solids, Vector3(cut.get_center().x, -0.08, cut.get_center().y), Vector3(cut.size.x, 0.16, cut.size.y))
	gs.disabled = true
	# The dark bed under the paving, with the same hole in it.
	if under != null:
		var mat := under.material_override
		var pm := under.mesh as PlaneMesh
		var ux0 := under.position.x - pm.size.x * 0.5
		var ux1 := under.position.x + pm.size.x * 0.5
		var uz0 := under.position.z - pm.size.y * 0.5
		var uz1 := under.position.z + pm.size.y * 0.5
		for r: Rect2 in [Rect2(ux0, uz0, ux1 - ux0, h.position.y - uz0), Rect2(ux0, h.end.y, ux1 - ux0, uz1 - h.end.y),
				Rect2(ux0, h.position.y, h.position.x - ux0, h.size.y), Rect2(h.end.x, h.position.y, ux1 - h.end.x, h.size.y)]:
			var mi := MeshInstance3D.new()
			var q := PlaneMesh.new()
			q.size = r.size
			mi.mesh = q
			mi.material_override = mat
			mi.position = Vector3(r.get_center().x, under.position.y, r.get_center().y)
			under.get_parent().add_child(mi)
		under.visible = false

func _floor_box(solids: Node3D, pos: Vector3, size: Vector3) -> void:
	if size.x <= 0.01 or size.z <= 0.01:
		return
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	cs.shape = b
	cs.position = pos
	solids.add_child(cs)

## Every flagstone over the hole drops on its own, nearest Space Nomad first, and the broken vault under it comes down too.
func _drop_slabs() -> void:
	for mi in _slab_meshes:
		mi.visible = false
	var player := car.get("player") as Node3D
	var pp := hall.to_local(player.global_position)
	var heap_c := Vector2(HOLE.get_center().x, HOLE.get_center().y)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4421
	for r: Rect2 in court.get("hole_slabs"):
		var k := Kit.new()
		k.tint = Color(1, 1, 1) * rng.randf_range(0.55, 0.9)
		k.box(M.SLAB, Vector3.ZERO, Vector3(r.size.x - 0.03, 0.14, r.size.y - 0.03), Basis.IDENTITY, 0, 0.03)
		var c := r.get_center()
		var delay := Vector2(c.x - pp.x, c.y - pp.z).length() * 0.045 + rng.randf_range(0.0, 0.08)
		_add_piece(k.one_mesh(), Vector3(c.x, -0.07, c.y), delay, heap_c, rng, 0.07)
	# Vault stones from round the broken crown.
	for i in 34:
		var k := Kit.new()
		k.tint = Color(1, 1, 1) * rng.randf_range(0.45, 0.75)
		var sz := Vector3(rng.randf_range(0.3, 0.8), rng.randf_range(0.22, 0.45), rng.randf_range(0.3, 0.7))
		k.box(M.ASHLAR if i % 3 != 0 else M.RUBBLE, Vector3.ZERO, sz, Basis.IDENTITY, 0, 0.03)
		var x := rng.randf_range(HOLE.position.x, HOLE.end.x)
		var z := rng.randf_range(HOLE.position.y, HOLE.end.y)
		_add_piece(k.one_mesh(), Vector3(x, canal.vault_y(x) + rng.randf_range(0.0, 0.5), z), rng.randf_range(0.1, 0.7), heap_c, rng, sz.y * 0.5)

func _add_piece(mesh: Mesh, at: Vector3, delay: float, heap_c: Vector2, rng: RandomNumberGenerator, half_h: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	_slab_root.add_child(mi)
	# Lands near where it fell from, drawn a little toward the middle: a heap of broken paving, highest in the centre.
	var end2 := Vector2(at.x, at.z).lerp(heap_c, rng.randf_range(0.05, 0.3)) + Vector2(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.6, 0.6))
	var heap := 0.75 * clampf(1.0 - end2.distance_to(heap_c) / 5.5, 0.0, 1.0)
	_pieces.append({
		"node": mi, "delay": delay, "v": Vector3((end2.x - at.x) * 0.9, rng.randf_range(-0.5, 0.5), (end2.y - at.z) * 0.9),
		"spin": Vector3(rng.randf_range(-3.0, 3.0), rng.randf_range(-1.5, 1.5), rng.randf_range(-3.0, 3.0)),
		"rest_y": canal.fy + half_h + heap * rng.randf_range(0.5, 1.0),
		"rest_rot": Vector3(rng.randf_range(-0.35, 0.35), rng.randf() * TAU, rng.randf_range(-0.35, 0.35)),
		"done": false,
	})

func _update_pieces(delta: float) -> void:
	if _pieces.is_empty():
		return
	var any_left := false
	for pc in _pieces:
		if pc.done:
			continue
		any_left = true
		pc.delay = float(pc.delay) - delta
		if float(pc.delay) > 0.0:
			continue
		var mi: MeshInstance3D = pc.node
		var v: Vector3 = pc.v
		v.y -= 22.0 * delta
		pc.v = v
		mi.position += v * delta
		mi.rotation += (pc.spin as Vector3) * delta
		if mi.position.y <= float(pc.rest_y):
			mi.position.y = float(pc.rest_y)
			mi.rotation = pc.rest_rot
			pc.done = true
			if randf() < 0.18:
				_dust(mi.position, 14, 0.4, 2.0, 1.2, Color(0.55, 0.52, 0.48, 0.45), 1.2)
				_sfx_accent("debris", mi.position, -2.0)
	if not any_left:
		_pieces.clear()

## The fall lasts fall_watch_duration: Space Nomad's gravity is eased down for the drop so it can be watched, and the camera pulls
## back. Both go back to normal on landing.
func _start_fall_watch() -> void:
	var player := car.get("player") as Node3D
	if player == null:
		return
	if fall_watch_duration > 0.0 and "gravity" in player:
		var g := float(player.get("gravity"))
		var drop := absf(canal.fy) * _s()
		var want := 2.0 * drop / (fall_watch_duration * fall_watch_duration)
		if want < g:
			_player_gravity = g
			player.set("gravity", want)
	_spring = player.get_node_or_null("CameraPivot/SpringArm3D") as SpringArm3D
	if _spring != null and fall_camera_pullback > 1.0:
		_spring_len = _spring.spring_length
		create_tween().tween_property(_spring, "spring_length", _spring_len * fall_camera_pullback, minf(0.6, fall_watch_duration * 0.4))

func _end_fall_watch(player: Node3D) -> void:
	if _player_gravity > 0.0:
		player.set("gravity", _player_gravity)
		_player_gravity = -1.0
	if _spring != null and is_instance_valid(_spring) and _spring_len > 0.0:
		create_tween().tween_property(_spring, "spring_length", _spring_len, 0.8).set_trans(Tween.TRANS_SINE)

func _exit_tree() -> void:
	if car == null or not is_instance_valid(car) or _player_gravity <= 0.0:
		return
	var player := car.get("player") as Node3D
	if player != null:
		player.set("gravity", _player_gravity)

## Space Nomad hits the canal floor: the dark closes in, torchlight and the shaft of daylight take over.
func _on_player_landed(player: Node3D) -> void:
	phase = Phase.LANDED
	_t = 0.0
	_end_fall_watch(player)
	_add_shake(0.7)
	_dust(hall.to_local(player.global_position), 60, 1.2, 3.0, 2.0, Color(0.58, 0.55, 0.5, 0.5), 1.6)
	car.call("_set_prompt", "")
	# Open-sky ash and sky reflections belong to the courtyard, not down here.
	var ash := hall.get_node_or_null("AshMotes")
	if ash != null:
		ash.visible = false
	car.call("_update_counter")
	if _env != null:
		var tw := create_tween().set_parallel(true)
		tw.tween_property(_env, "ambient_light_energy", 0.12, 2.5)
		tw.tween_property(_env, "fog_light_color", Color(0.16, 0.15, 0.15), 2.5)
		tw.tween_property(_env, "fog_density", 0.011, 2.5)
		tw.tween_property(_env, "tonemap_exposure", 1.2, 2.5)
		_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
		_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		_env.ambient_light_color = Color(0.5, 0.47, 0.45)

# ---------------------------------------------------------------- boss signals

func _on_boss_landed() -> void:
	if phase == Phase.INTRO and not cin.active:
		intro_finished()
	car.call("_set_prompt", "LEFT CLICK TO SLASH // DEFEAT THE " + CheatState.display_name(BOSS_NAME))
	if _boss_bar == null:
		return
	create_tween().tween_property(_boss_bar, "modulate:a", 1.0, 0.5).set_delay(0.2)
	var cl := car.get("counter_label") as Label
	if cl != null:
		create_tween().tween_property(cl, "position:y", 78.0, 0.3)

func _on_boss_attack_started(attack: String) -> void:
	var tip := "ROLL CLEAR"
	match attack:
		"GREATAXE CLEAVE":
			tip = "STEP OUT OF THE CHOP // JUMP THE SHOCKWAVE"
		"SKY DIVE":
			tip = "HE DIVES IN %d S // GET INSIDE AN OPEN CELL" % int(round(float(boss.get("sky_duration"))))
		"WINGED LUNGE":
			tip = "SPRINT OR ROLL OUT OF THE LANE"
		"DEMON SWEEP":
			tip = "BACK OUT OF HIS REACH"
		"DEMON ROAR":
			tip = "STOP SWINGING // GET CLEAR"
	if CheatState.show_attack_hints(): # boss attack captions: tutorial only unless the ATTACK HINTS cheat is on
		car.call("_set_prompt", "%s // %s" % [attack, tip])

func _on_boss_hit_player(src: Node3D, damage: float) -> void:
	_apply_hit(src, damage * Elements.get_multiplier(str(src.get("enemy_element")), Elements.starting_weapon_element))

## The sky-dive slam: its flat damage (demon_dive_slam_damage), as set.
func _on_boss_slam_hit(src: Node3D, damage: float) -> void:
	_apply_hit(src, damage)

func _apply_hit(src: Node3D, dmg: float) -> void:
	var player := car.get("player") as CharacterBody3D
	if bool(car.get("is_exiting")) or player == null or PlayerHealth.is_dead:
		return
	if not PlayerHealth.damage(dmg):
		return
	car.call("_show_banner", "HIT // -%d HP" % int(round(dmg)))
	var away := player.global_position - src.global_position
	away.y = 0.0
	if away.length_squared() > 0.0001:
		player.velocity += away.normalized() * 8.0
	if not PlayerHealth.is_dead and player.has_method("play_action_clip"):
		player.call("play_action_clip", &"hit_chest", 1.0)
	_add_shake(0.5)
	car.call("_after_player_hit", src)

func _on_boss_defeated(b: Node3D) -> void:
	boss_defeated = true
	phase = Phase.WON
	BossMusic.stop()
	var lo := mini(chip_min, chip_max)
	var hi := maxi(chip_min, chip_max)
	_drop_boss_chips(b.global_position + Vector3(0.0, 1.4, 0.0), randi_range(lo, hi))
	if _boss_bar != null:
		var tw := create_tween()
		tw.tween_interval(0.7) # let the last of the bar drain
		tw.tween_property(_boss_bar, "modulate:a", 0.0, 0.5)
		tw.tween_callback(_boss_bar.hide)
	var cl := car.get("counter_label") as Label
	if cl != null:
		create_tween().tween_property(cl, "position:y", 40.0, 0.5).set_delay(1.2)
	car.call("_try_unlock")
	car.call("_show_banner", CheatState.display_name(BOSS_NAME) + " DEFEATED // EXIT UNLOCKED")

## The whole jackpot flies to Space Nomad from anywhere in the car and counts up in DATA CHIPS.
func _drop_boss_chips(origin: Vector3, count: int) -> void:
	for i in count:
		var chip := Node3D.new()
		chip.set_script(load(DataChips.PICKUP_SCRIPT_PATH))
		chip.set("magnet_radius", 200.0)
		chip.set("is_magenta", i % 2 == 1)
		var ang := randf() * TAU
		var out := randf_range(1.5, 4.5)
		chip.set("burst_velocity", Vector3(cos(ang) * out, randf_range(2.5, 6.0), sin(ang) * out))
		chip.position = car.to_local(origin) + Vector3(cos(ang) * 0.4, 0.1, sin(ang) * 0.4)
		car.add_child(chip)

## Portcullis grinds up into its slot; daylight at the top of the stair brightens.
func open_gate() -> void:
	if canal == null:
		return
	var tw := create_tween().set_parallel(true)
	if canal.portcullis != null:
		tw.tween_property(canal.portcullis, "position:y", canal.fy + Canal.GATE_SPRING + Canal.GATE_HW + 0.3, 3.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if canal.gate_light != null:
		tw.tween_property(canal.gate_light, "light_energy", 2.6, 2.4)
	if canal.exit_glow != null:
		var m := canal.exit_glow.material_override as StandardMaterial3D
		if m != null:
			tw.tween_property(m, "albedo_color", Color(1.3, 1.32, 1.4), 2.4)
	_sfx_accent("chain", Vector3(0.0, canal.fy + 2.0, Canal.CZ_N), 6.0)
	_sfx_accent("stone_echo", Vector3(0.0, canal.fy + 2.0, Canal.CZ_N), 2.0)

# ---------------------------------------------------------------- effects

func _dust(at: Vector3, n: int, radius: float, speed: float, size: float, col: Color, life: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.85
	p.amount = n
	p.lifetime = life
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = speed * 0.3
	p.initial_velocity_max = speed
	p.gravity = Vector3(0.0, -1.5, 0.0)
	p.damping_min = 1.5
	p.damping_max = 3.0
	p.scale_amount_min = 0.4
	p.scale_amount_max = 1.2
	var g := Gradient.new()
	g.colors = PackedColorArray([col, Color(col.r, col.g, col.b, 0.0)])
	p.color_ramp = g
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = DemonScript._soft_dot()
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = at
	hall.add_child(p)
	p.emitting = true
	get_tree().create_timer(life + 4.0).timeout.connect(p.queue_free)
	return p

## Stone chips kicked up from the slab joints while the floor rumbles (hall metres).
func _chips(at: Vector3, n: int) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = maxi(n, 1)
	p.lifetime = 1.1
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(1.2, 0.02, 1.2)
	p.direction = Vector3.UP
	p.spread = 35.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 4.0
	p.gravity = Vector3(0.0, -14.0, 0.0)
	p.angular_velocity_min = -360.0
	p.angular_velocity_max = 360.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.4
	var bm := BoxMesh.new()
	bm.size = Vector3(0.07, 0.045, 0.06)
	bm.material = M.get_mat(M.RUBBLE)
	p.mesh = bm
	p.position = at + Vector3(0.0, 0.03, 0.0)
	hall.add_child(p)
	p.emitting = true
	get_tree().create_timer(3.0).timeout.connect(p.queue_free)

func _sfx_accent(name: String, hall_pos: Vector3, db: float) -> void:
	var mgr := get_node_or_null("/root/RoomCharacterSfxManager")
	if mgr != null and mgr.has_method("play_accent"):
		mgr.call("play_accent", name, hall.to_global(hall_pos), db)

func _add_shake(strength: float) -> void:
	_shake = maxf(_shake, clampf(strength, 0.0, 1.0))
	if cin != null and cin.active: # the cutscene camera shakes with it
		cin.add_shake(clampf(strength, 0.0, 1.0) * 0.14)

## Shifts only the picture (lens offset), so it adds to the train's own wobble and never moves the player.
func _update_shake(delta: float, player: Node3D) -> void:
	var cam := player.get("player_camera") as Camera3D
	if cam == null or (_shake <= 0.0 and cam.h_offset == 0.0 and cam.v_offset == 0.0):
		return
	_shake = maxf(_shake - delta * 1.7, 0.0)
	var s := _shake * _shake * 0.3
	if bool(player.get("inventory_open")):
		s = 0.0
	var pt: float = car.get("pulse_time")
	cam.h_offset = s * (sin(pt * 61.0) + 0.6 * sin(pt * 97.0 + 1.3))
	cam.v_offset = s * (sin(pt * 73.0 + 0.7) + 0.6 * sin(pt * 113.0))

# ---------------------------------------------------------------- health bar (project font, top of the screen)

func _build_boss_bar() -> void:
	var hud := car.get("hud") as CanvasLayer
	if hud == null:
		return
	_boss_bar = Control.new()
	_boss_bar.name = "BossBar"
	_boss_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_boss_bar.offset_left = -310.0
	_boss_bar.offset_right = 310.0
	_boss_bar.offset_top = 12.0
	_boss_bar.offset_bottom = 76.0
	_boss_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_bar.modulate.a = 0.0
	hud.add_child(_boss_bar)
	var title := Label.new()
	title.text = CheatState.display_name(BOSS_NAME)
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_bottom = 34.0
	car.call("_style_label", title, 28, Color(1.0, 0.88, 0.78), Color(0.22, 0.05, 0.02))
	_boss_bar.add_child(title)
	var frame := _bar_rect(_boss_bar, Color(0.06, 0.03, 0.02, 0.95), 0.0)
	frame.offset_top = 37.0
	var rim := _bar_rect(frame, Color(0.78, 0.5, 0.3), 2.0)
	var back := _bar_rect(rim, Color(0.1, 0.05, 0.04), 2.0)
	_bar_trail = _bar_rect(back, Color(1.0, 0.82, 0.45), 0.0)
	_bar_fill = _bar_rect(back, Color(0.86, 0.26, 0.1), 0.0)
	_bar_rect(_bar_fill, Color(1.0, 0.7, 0.45, 0.45), 0.0).anchor_bottom = 0.35
	_bar_flash = _bar_rect(back, Color(1.0, 1.0, 1.0, 0.0), 0.0)
	# The grille shield: a thin iron strip under the bar while he carries it.
	_shield_bar = ColorRect.new()
	_shield_bar.color = Color(0.05, 0.05, 0.06, 0.9)
	_shield_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_shield_bar.offset_left = 110.0
	_shield_bar.offset_right = -110.0
	_shield_bar.offset_top = 3.0
	_shield_bar.offset_bottom = 11.0
	_shield_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shield_bar.visible = false
	_boss_bar.add_child(_shield_bar)
	_shield_fill = _bar_rect(_shield_bar, Color(0.7, 0.74, 0.8), 1.5)

func _bar_rect(parent: Control, col: Color, inset: float) -> ColorRect:
	var r := ColorRect.new()
	r.color = col
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.offset_left = inset
	r.offset_top = inset
	r.offset_right = -inset
	r.offset_bottom = -inset
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r

## The red part drops at once, the pale part behind it drains after.
func _on_boss_hp_changed(hp: float, max_hp: float) -> void:
	if _bar_fill == null:
		return
	var f := clampf(hp / maxf(max_hp, 0.01), 0.0, 1.0)
	if f < _bar_fill.anchor_right:
		_bar_flash.color.a = 0.8
		create_tween().tween_property(_bar_flash, "color:a", 0.0, 0.22)
	create_tween().tween_property(_bar_fill, "anchor_right", f, 0.08)
	if _bar_trail_tween != null and _bar_trail_tween.is_valid():
		_bar_trail_tween.kill()
	_bar_trail_tween = create_tween()
	_bar_trail_tween.tween_interval(0.2)
	_bar_trail_tween.tween_property(_bar_trail, "anchor_right", f, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
