extends Node
## The ten creature totems of the Wildgrass Car (boss rack sets "wildgrass" and "wildgrass_2" in relic_defs.gd). One node, a child of the
## Relics autoload (relics_live.gd), so a caught creature works in every car. A creature Space Nomad owns is summoned once
## per car, on entrance: it pops out of a burst of star dust, follows along, uses its one signature move at the right
## moment and then goes home. Each creature has its own move:
##
##   creature_cindrake  KILN BURST   a fire nova scorches and shoves every enemy around you (first enemy in range)
##   creature_tidewyrm  TIDE MEND    heals you and washes enemies back (when your health first runs low)
##   creature_cragback  STONE GUARD  rolls in front of the first hit, blocks it, and guards a little longer
##   creature_rimewing  WHITEOUT     a freezing gust stuns and slows the enemies around you (first enemy in range)
##   creature_gloopcap  SPORE VEIL   a poison cloud on the nearest enemy that eats at and slows whatever stands in it
##   creature_sootfist  CINDER COMBO  dashes at the nearest enemy: three burning punches, the last one a knockback and a daze
##   creature_jelliback BUBBLE TONIC  refills Over Charge the moment it runs low (twice)
##   creature_nibbloaf  SNACK SHARE   tosses you an HP Stim-Pack as soon as you have room for one
##   creature_chillump  COLD SNAP     locks the nearest enemy in a cage of ice for a long stun
##   creature_wispaw    WISP CHASE    sets a wisp on each of the nearest enemies; it burns them and hops on when they fall
##
## Enemies are hurt, stunned, slowed and pushed only through the car's own totem manager (deal_damage / stun_enemy /
## slow_enemy / push_enemy), so bosses stay immune to control as usual. Hits on Space Nomad arrive through
## PlayerHealth.damage_filter; the filter that was already there is called first.

const Creature := preload("res://scripts/wildgrass_creature.gd")
const Star := preload("res://scripts/master_star_model.gd")
const PlayerHealth := preload("res://scripts/player_health.gd")
const PlayerOvercharge := preload("res://scripts/player_overcharge.gd")
const StimPacks := preload("res://scripts/stim_packs.gd")
const FONT_PATH := "res://fonts/frosty_ui.tres"

@export_group("Summon")
@export var summon_enabled: bool = true
## Seconds after entering a car before the first creature appears; each further one follows summon_stagger later.
@export var summon_delay: float = 1.4
@export var summon_stagger: float = 0.7
@export var summon_scale: float = 1.0
## How far from Space Nomad a summoned creature keeps while it follows.
@export var summon_follow_distance: float = 1.8
@export var summon_follow_speed: float = 9.0
## Enemies this close set off the attacking moves (the two bursts also wait until the enemy is well inside their radius).
@export var summon_trigger_range: float = 9.0
## Seconds a creature stays after its move before it goes home.
@export var summon_leave_delay: float = 1.5
## Scene file names (without .tscn) where nothing is summoned.
@export var summon_skip_scenes: PackedStringArray = PackedStringArray(["wildgrass_car_1"])
@export_group("Cindrake // Kiln Burst")
@export var kiln_burst_radius: float = 7.5
@export var kiln_burst_damage: float = 3.0
@export var kiln_burst_knockback: float = 7.0
@export_group("Tidewyrm // Tide Mend")
@export var tide_mend_heal: float = 30.0
## It mends when health falls to this share of the maximum.
@export_range(0.05, 1.0, 0.01) var tide_mend_hp_trigger: float = 0.65
@export var tide_mend_push_radius: float = 5.0
@export var tide_mend_push: float = 6.0
@export_group("Cragback // Stone Guard")
## Hits blocked outright, starting with the one that set it off.
@export var stone_guard_blocks: int = 2
## The guard waits this long for its remaining blocks, then crumbles.
@export var stone_guard_seconds: float = 6.0
@export_group("Rimewing // Whiteout")
@export var whiteout_radius: float = 8.5
@export var whiteout_stun_seconds: float = 2.5
## Move speed of gusted enemies afterwards (0.5 = half speed) and for how long.
@export var whiteout_slow: float = 0.5
@export var whiteout_slow_seconds: float = 5.0
@export var whiteout_damage: float = 1.0
@export_group("Gloopcap // Spore Veil")
@export var spore_veil_radius: float = 4.5
@export var spore_veil_seconds: float = 6.0
@export var spore_veil_tick: float = 0.75
@export var spore_veil_tick_damage: float = 0.5
@export var spore_veil_slow: float = 0.6
@export_group("Sootfist // Cinder Combo")
## It goes for an enemy this close to it.
@export var cinder_combo_range: float = 7.0
@export var cinder_combo_hits: int = 3
@export var cinder_combo_hit_damage: float = 1.5
## Seconds between punches.
@export var cinder_combo_beat: float = 0.2
## The last punch: how hard it throws the enemy and how long it stays dazed.
@export var cinder_combo_knockback: float = 9.0
@export var cinder_combo_stun_seconds: float = 1.2
@export_group("Jelliback // Bubble Tonic")
## It refills Over Charge when the bar falls to this share of the maximum.
@export_range(0.0, 0.9, 0.01) var bubble_tonic_trigger: float = 0.25
## How many refills it has in it before it goes home.
@export var bubble_tonic_refills: int = 2
@export_group("Nibbloaf // Snack Share")
## HP Stim-Packs it hands over (never past the carry limit).
@export var snack_share_stim_packs: int = 1
@export_group("Chillump // Cold Snap")
## It freezes an enemy this close to it.
@export var cold_snap_range: float = 8.0
@export var cold_snap_stun_seconds: float = 4.0
@export var cold_snap_damage: float = 2.0
@export_group("Wispaw // Wisp Chase")
## How many enemies get a wisp.
@export var wisp_chase_targets: int = 3
@export var wisp_chase_seconds: float = 6.0
@export var wisp_chase_tick: float = 0.5
@export var wisp_chase_tick_damage: float = 0.4
## When its enemy falls a wisp hops to another one this close (0 = it just goes out).
@export var wisp_chase_jump_range: float = 7.0

var _prev_filter: Callable = Callable()
var _host_id: int = 0
var _t: float = 0.0
## One per summoned creature: {kind, at, node, state, t, slot} with state "wait" / "follow" / "act" / "leave" / "done".
var _pals: Array = []
var _guard_left: int = 0
var _guard_until: float = 0.0
var _guard_ring: Node3D
var _clouds: Array = [] # {node, at, left, tick}
var _wisps: Array = [] # {node, target, left, tick, turn}
var _tonic_left: int = 0
var _soft_tex: GradientTexture2D
var _font: Font

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_prev_filter = PlayerHealth.damage_filter
	PlayerHealth.damage_filter = _filter_damage
	if ResourceLoader.exists(FONT_PATH):
		_font = load(FONT_PATH) as Font

func _mgr() -> Node:
	var live := get_parent()
	if live == null:
		return null
	var m = live.get("manager")
	return m as Node if m != null and is_instance_valid(m) and (m as Node).is_inside_tree() else null

func _player(m: Node) -> Node3D:
	var p = m.get("player")
	return p as Node3D if p != null and is_instance_valid(p) else null

func _host(m: Node) -> Node3D:
	var h = m.get("host")
	return h as Node3D if h != null and is_instance_valid(h) else null

func _pal(kind: String) -> Dictionary:
	for p in _pals:
		if str(p["kind"]) == kind:
			return p
	return {}

func _near(m: Node, at: Vector3, radius: float) -> Array:
	var out: Array = []
	for e in m.call("get_enemies"):
		var n := e as Node3D
		if n != null and Vector2(n.global_position.x - at.x, n.global_position.z - at.z).length() <= radius:
			out.append(n)
	return out

# ---------------------------------------------------------------- hits on Space Nomad (Stone Guard)

func _filter_damage(amount: float) -> float:
	var out := amount
	if _prev_filter.is_valid():
		out = float(_prev_filter.call(amount))
	if out <= 0.0 or PlayerHealth.is_dead or PlayerHealth.is_invulnerable():
		return out
	var pal := _pal("cragback")
	if pal.is_empty():
		return out
	var st := str(pal["state"])
	if st == "follow":
		_start_guard(pal)
	if _guard_left > 0 and (st == "follow" or st == "act"):
		_guard_left -= 1
		_block_fx(pal)
		if _guard_left <= 0:
			_guard_until = 0.0
		return 0.0
	return out

func _start_guard(pal: Dictionary) -> void:
	var m := _mgr()
	if m == null:
		return
	var p := _player(m)
	var host := _host(m)
	var n := pal["node"] as Node3D
	if p == null or host == null or not is_instance_valid(n):
		return
	pal["state"] = "act"
	pal["t"] = 0.0
	_guard_left = maxi(stone_guard_blocks, 1)
	_guard_until = _t + stone_guard_seconds
	var f := _facing(p)
	n.global_position = p.global_position + f * 1.0
	n.rotation.y = atan2(f.x, f.z)
	n.call("crouch", 0.08)
	# a ring of stones turning round Space Nomad while the guard holds
	_guard_ring = Node3D.new()
	_guard_ring.name = "StoneGuard"
	host.add_child(_guard_ring)
	for i in 6:
		var s := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.16
		sm.height = 0.26
		sm.radial_segments = 7
		sm.rings = 4
		s.mesh = sm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.62, 0.55, 0.42) if i % 2 == 0 else Color(0.5, 0.44, 0.34)
		mat.roughness = 0.95
		s.material_override = mat
		var a := TAU * float(i) / 6.0
		s.position = Vector3(cos(a) * 1.15, 0.9 + 0.25 * sin(a * 2.0), sin(a) * 1.15)
		s.rotation = Vector3(a, a * 2.0, 0.0)
		_guard_ring.add_child(s)

func _block_fx(pal: Dictionary) -> void:
	var m := _mgr()
	if m == null:
		return
	var p := _player(m)
	var host := _host(m)
	if p == null or host == null:
		return
	Star.dust(host, p.global_position + Vector3(0, 1.0, 0), Color(0.75, 0.64, 0.45), 26, 3.6)
	_float(host, p.global_position + Vector3(0, 2.2, 0), "STONE GUARD", Color(0.75, 0.9, 0.55))
	var n := pal["node"] as Node3D
	if is_instance_valid(n):
		n.call("flinch", Color(0.9, 0.85, 0.7))

# ---------------------------------------------------------------- per frame

func _process(delta: float) -> void:
	_t += delta
	var m := _mgr()
	if m == null:
		_drop_all()
		_host_id = 0
		return
	var host := _host(m)
	var p := _player(m)
	if host == null or p == null:
		return
	if host.get_instance_id() != _host_id:
		_host_id = host.get_instance_id()
		_enter_car(m, host)
	if PlayerHealth.is_dead:
		return
	for i in _pals.size():
		_step_pal(m, host, p, _pals[i], delta)
	if _guard_ring != null and is_instance_valid(_guard_ring):
		_guard_ring.global_position = p.global_position
		_guard_ring.rotation.y += delta * 2.6
	_step_clouds(m, delta)
	_step_wisps(m, host, delta)

func _drop_all() -> void:
	for pal in _pals:
		var n = pal.get("node")
		if n != null and is_instance_valid(n):
			(n as Node).queue_free()
	_pals.clear()
	_clouds.clear()
	for w in _wisps:
		var wn = w.get("node")
		if wn != null and is_instance_valid(wn):
			(wn as Node).queue_free()
	_wisps.clear()
	_tonic_left = 0
	_guard_left = 0
	_guard_ring = null

func _enter_car(m: Node, host: Node3D) -> void:
	_drop_all()
	_t = 0.0
	if not summon_enabled:
		return
	if summon_skip_scenes.has(host.scene_file_path.get_file().get_basename()):
		return
	var slot := 0
	for kind in Creature.KINDS:
		if bool(m.call("has_relic", str(Creature.info(kind)["totem"]))):
			_pals.append({"kind": kind, "at": summon_delay + summon_stagger * slot, "node": null, "state": "wait", "t": 0.0, "slot": slot})
			slot += 1

func _facing(p: Node3D) -> Vector3:
	if p.has_method("get_facing_direction"):
		return p.call("get_facing_direction")
	return -p.global_transform.basis.z

func _slot_offset(p: Node3D, slot: int) -> Vector3:
	var f := _facing(p)
	var side := Vector3(f.z, 0.0, -f.x)
	var spots := [side * 1.0 - f * 0.4, -side * 1.0 - f * 0.4, side * 0.5 - f * 1.3, -side * 0.5 - f * 1.3, -f * 2.0,
		side * 1.6 - f * 1.3, -side * 1.6 - f * 1.3, side * 1.1 - f * 2.2, -side * 1.1 - f * 2.2, -f * 3.0]
	return (spots[slot % spots.size()] as Vector3) * summon_follow_distance

func _step_pal(m: Node, host: Node3D, p: Node3D, pal: Dictionary, delta: float) -> void:
	var st := str(pal["state"])
	if st == "done":
		return
	if st == "wait":
		if _t < float(pal["at"]):
			return
		var c := Creature.new()
		c.name = "Summon_%s" % str(pal["kind"])
		host.add_child(c)
		c.call("setup", str(pal["kind"]))
		c.scale = Vector3.ONE * summon_scale
		c.global_position = p.global_position + _slot_offset(p, int(pal["slot"]))
		c.call("appear", 0.5)
		Star.dust(host, c.global_position + Vector3(0, 0.6, 0), Star.GOLD, 26, 3.0)
		pal["node"] = c
		pal["state"] = "follow"
		pal["t"] = 0.0
		return
	var n := pal["node"] as Node3D
	if not is_instance_valid(n):
		pal["state"] = "done"
		return
	pal["t"] = float(pal["t"]) + delta
	match st:
		"follow":
			_follow(p, n, pal, delta)
			if float(pal["t"]) > 0.7:
				_try_move(m, host, p, n, pal)
		"act":
			if str(pal["kind"]) == "cragback":
				var f := _facing(p)
				n.global_position = n.global_position.lerp(p.global_position + f * 1.0, clampf(delta * 10.0, 0.0, 1.0))
				if _guard_left <= 0 or _t > _guard_until:
					_guard_left = 0
					if _guard_ring != null and is_instance_valid(_guard_ring):
						Star.dust(host, p.global_position + Vector3(0, 0.9, 0), Color(0.7, 0.6, 0.42), 18, 2.4)
						_guard_ring.queue_free()
					_guard_ring = null
					pal["state"] = "leave"
					pal["t"] = 0.0
		"leave":
			_follow(p, n, pal, delta)
			if float(pal["t"]) > summon_leave_delay:
				Star.dust(host, n.global_position + Vector3(0, 0.6, 0), Star.GOLD, 22, 2.6)
				var wait_t: float = n.call("vanish", 0.6)
				get_tree().create_timer(wait_t + 0.1, false).timeout.connect(func() -> void:
					if is_instance_valid(n):
						n.queue_free())
				pal["state"] = "done"

func _follow(p: Node3D, n: Node3D, pal: Dictionary, delta: float) -> void:
	var want := p.global_position + _slot_offset(p, int(pal["slot"]))
	want.y = p.global_position.y
	var to := want - n.global_position
	var d := to.length()
	if d > 14.0: # left behind (a teleport, a cutscene): catch up at once
		n.global_position = want
		return
	if d > 0.25:
		var step := minf(summon_follow_speed * delta * clampf(d / 2.0, 0.25, 1.6), d)
		n.global_position += to / d * step
		var flat := Vector3(to.x, 0.0, to.z)
		if flat.length() > 0.05:
			n.rotation.y = lerp_angle(n.rotation.y, atan2(flat.x, flat.z), clampf(delta * 8.0, 0.0, 1.0))
		if d > 0.9 and float(pal.get("hop_at", 0.0)) < _t:
			pal["hop_at"] = _t + 0.34
			n.call("hop", 0.16, 0.3)
	else:
		var f := _facing(p)
		n.rotation.y = lerp_angle(n.rotation.y, atan2(f.x, f.z), clampf(delta * 4.0, 0.0, 1.0))

func _try_move(m: Node, host: Node3D, p: Node3D, n: Node3D, pal: Dictionary) -> void:
	var kind := str(pal["kind"])
	match kind:
		"cindrake":
			if not _near(m, n.global_position, minf(summon_trigger_range, kiln_burst_radius * 0.75)).is_empty():
				_act(pal)
				_kiln_burst(m, host, n)
		"tidewyrm":
			if PlayerHealth.fraction() <= tide_mend_hp_trigger:
				_act(pal)
				_tide_mend(m, host, p, n)
		"rimewing":
			if not _near(m, n.global_position, minf(summon_trigger_range, whiteout_radius * 0.75)).is_empty():
				_act(pal)
				_whiteout(m, host, n)
		"gloopcap":
			var foes := _near(m, p.global_position, summon_trigger_range)
			if not foes.is_empty():
				_act(pal)
				_spore_veil(host, n, foes)
		"sootfist":
			var marks := _near(m, n.global_position, cinder_combo_range)
			if not marks.is_empty():
				_act(pal)
				_cinder_combo(m, host, n, _closest(marks, n.global_position))
		"jelliback":
			if PlayerOvercharge.fraction() <= bubble_tonic_trigger:
				_act(pal)
				_bubble_tonic(m, host, p, n)
		"nibbloaf":
			if snack_share_stim_packs > 0 and not StimPacks.is_full():
				_act(pal)
				_snack_share(m, host, p, n)
		"chillump":
			var cold := _near(m, n.global_position, cold_snap_range)
			if not cold.is_empty():
				_act(pal)
				_cold_snap(m, host, n, _closest(cold, n.global_position))
		"wispaw":
			var prey := _near(m, p.global_position, summon_trigger_range)
			if not prey.is_empty():
				_act(pal)
				_wisp_chase(m, host, n, prey)

func _act(pal: Dictionary) -> void:
	pal["state"] = "act"
	pal["t"] = 0.0

func _done_acting(kind: String) -> void:
	var pal := _pal(kind)
	if not pal.is_empty() and str(pal["state"]) == "act":
		pal["state"] = "leave"
		pal["t"] = 0.0

func _closest(list: Array, at: Vector3) -> Node3D:
	var best := list[0] as Node3D
	for e in list:
		if (e as Node3D).global_position.distance_squared_to(at) < best.global_position.distance_squared_to(at):
			best = e as Node3D
	return best

## The middle of an enemy, for effects that should sit on its body and not at its feet.
func _chest(t: Node3D) -> Vector3:
	if t.has_method("get_hit_center"):
		var c = t.call("get_hit_center")
		if c is Vector3:
			return c
	return t.global_position + Vector3(0, 1.0, 0)

# ---------------------------------------------------------------- the moves

func _kiln_burst(m: Node, host: Node3D, n: Node3D) -> void:
	n.call("set_charge", true)
	_float(host, n.global_position + Vector3(0, 1.9, 0), "KILN BURST", Color(1.0, 0.6, 0.2))
	await get_tree().create_timer(0.55, false).timeout
	if not is_instance_valid(n) or _mgr() != m:
		return
	n.call("set_charge", false)
	n.call("hop", 0.8, 0.45)
	await get_tree().create_timer(0.4, false).timeout
	if not is_instance_valid(n) or _mgr() != m:
		return
	var at := n.global_position
	_ring(host, at + Vector3(0, 0.15, 0), Color(1.0, 0.5, 0.12), kiln_burst_radius, 0.55)
	_ring(host, at + Vector3(0, 0.25, 0), Color(1.0, 0.85, 0.3), kiln_burst_radius * 0.7, 0.45)
	Star.dust(host, at + Vector3(0, 0.6, 0), Color(1.0, 0.5, 0.12), 48, 7.0)
	_flash(host, at + Vector3(0, 1.2, 0), Color(1.0, 0.55, 0.2), 6.0, kiln_burst_radius * 1.6)
	for e in _near(m, at, kiln_burst_radius):
		var t := e as Node3D
		var away := t.global_position - at
		away.y = 0.0
		m.call("deal_damage", t, kiln_burst_damage, "Fire", "creature_cindrake")
		if is_instance_valid(t) and away.length() > 0.01:
			m.call("push_enemy", t, away.normalized() * kiln_burst_knockback)
	_done_acting("cindrake")

func _tide_mend(m: Node, host: Node3D, p: Node3D, n: Node3D) -> void:
	n.call("hop", 0.5, 0.45)
	_float(host, n.global_position + Vector3(0, 1.9, 0), "TIDE MEND", Color(0.45, 0.85, 1.0))
	await get_tree().create_timer(0.4, false).timeout
	if not is_instance_valid(n) or not is_instance_valid(p) or _mgr() != m:
		return
	var at := p.global_position
	_ring(host, at + Vector3(0, 0.15, 0), Color(0.35, 0.8, 1.0), tide_mend_push_radius, 0.6)
	_ring(host, at + Vector3(0, 0.9, 0), Color(0.7, 0.95, 1.0), 1.6, 0.5)
	Star.dust(host, at + Vector3(0, 0.4, 0), Color(0.45, 0.85, 1.0), 34, 3.4)
	var before := PlayerHealth.current_health()
	PlayerHealth.heal(tide_mend_heal)
	_float(host, at + Vector3(0, 2.3, 0), "+%d" % int(round(PlayerHealth.current_health() - before)), Color(0.5, 1.0, 0.75))
	for e in _near(m, at, tide_mend_push_radius):
		var t := e as Node3D
		var away := t.global_position - at
		away.y = 0.0
		if away.length() > 0.01:
			m.call("push_enemy", t, away.normalized() * tide_mend_push)
	_done_acting("tidewyrm")

func _whiteout(m: Node, host: Node3D, n: Node3D) -> void:
	n.call("set_charge", true)
	_float(host, n.global_position + Vector3(0, 2.0, 0), "WHITEOUT", Color(0.7, 0.95, 1.0))
	await get_tree().create_timer(0.5, false).timeout
	if not is_instance_valid(n) or _mgr() != m:
		return
	n.call("set_charge", false)
	n.call("hop", 1.0, 0.5)
	await get_tree().create_timer(0.3, false).timeout
	if not is_instance_valid(n) or _mgr() != m:
		return
	var at := n.global_position
	_ring(host, at + Vector3(0, 0.2, 0), Color(0.75, 0.95, 1.0), whiteout_radius, 0.7)
	_ring(host, at + Vector3(0, 1.0, 0), Color(1.0, 1.0, 1.0), whiteout_radius * 0.8, 0.6)
	Star.dust(host, at + Vector3(0, 1.0, 0), Color(0.9, 0.97, 1.0), 60, 8.0)
	_flash(host, at + Vector3(0, 1.4, 0), Color(0.7, 0.9, 1.0), 4.0, whiteout_radius * 1.5)
	for e in _near(m, at, whiteout_radius):
		var t := e as Node3D
		m.call("deal_damage", t, whiteout_damage, "Frozen", "creature_rimewing")
		if is_instance_valid(t):
			m.call("stun_enemy", t, whiteout_stun_seconds)
			m.call("slow_enemy", t, whiteout_slow, whiteout_slow_seconds)
	_done_acting("rimewing")

func _spore_veil(host: Node3D, n: Node3D, foes: Array) -> void:
	var target := foes[0] as Node3D
	for e in foes:
		if (e as Node3D).global_position.distance_to(n.global_position) < target.global_position.distance_to(n.global_position):
			target = e as Node3D
	var at := target.global_position
	n.call("crouch", 0.3)
	_float(host, n.global_position + Vector3(0, 1.7, 0), "SPORE VEIL", Color(0.5, 1.0, 0.2))
	await get_tree().create_timer(0.35, false).timeout
	if not is_instance_valid(n) or not is_instance_valid(host):
		return
	n.call("hop", 0.3, 0.35)
	Star.dust(host, n.global_position + Vector3(0, 1.1, 0), Color(0.5, 1.0, 0.2), 24, 3.0)
	var cloud := CPUParticles3D.new()
	cloud.name = "SporeVeil"
	cloud.amount = 46
	cloud.lifetime = 1.8
	cloud.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	cloud.emission_sphere_radius = spore_veil_radius * 0.8
	cloud.direction = Vector3.UP
	cloud.spread = 180.0
	cloud.gravity = Vector3(0, 0.25, 0)
	cloud.initial_velocity_min = 0.1
	cloud.initial_velocity_max = 0.5
	cloud.scale_amount_min = 2.0
	cloud.scale_amount_max = 5.5
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)])
	cloud.color_ramp = ramp
	var q := QuadMesh.new()
	q.size = Vector2(0.3, 0.3)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(0.4, 1.0, 0.15, 0.55)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	gt.width = 32
	gt.height = 32
	mat.albedo_texture = gt
	q.material = mat
	cloud.mesh = q
	cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(cloud)
	cloud.global_position = at + Vector3(0, 0.9, 0)
	_ring(host, at + Vector3(0, 0.15, 0), Color(0.45, 1.0, 0.15), spore_veil_radius, 0.6)
	_clouds.append({"node": cloud, "at": at, "left": spore_veil_seconds, "tick": 0.0})
	_done_acting("gloopcap")

func _step_clouds(m: Node, delta: float) -> void:
	for i in range(_clouds.size() - 1, -1, -1):
		var c: Dictionary = _clouds[i]
		var node = c["node"]
		if node == null or not is_instance_valid(node):
			_clouds.remove_at(i)
			continue
		c["left"] = float(c["left"]) - delta
		c["tick"] = float(c["tick"]) - delta
		if float(c["tick"]) <= 0.0:
			c["tick"] = spore_veil_tick
			for e in _near(m, c["at"], spore_veil_radius):
				var t := e as Node3D
				m.call("deal_damage", t, spore_veil_tick_damage, "Poison", "creature_gloopcap")
				if is_instance_valid(t):
					m.call("slow_enemy", t, spore_veil_slow, spore_veil_tick + 0.2)
		if float(c["left"]) <= 0.0:
			var cp := node as CPUParticles3D
			cp.emitting = false
			get_tree().create_timer(2.0, false).timeout.connect(func() -> void:
				if is_instance_valid(cp):
					cp.queue_free())
			_clouds.remove_at(i)

# ---------------------------------------------------------------- the second five

func _cinder_combo(m: Node, host: Node3D, n: Node3D, target: Node3D) -> void:
	_float(host, n.global_position + Vector3(0, 1.9, 0), "CINDER COMBO", Color(1.0, 0.6, 0.2))
	n.call("crouch", 0.16)
	await get_tree().create_timer(0.22, false).timeout
	if not is_instance_valid(n) or _mgr() != m:
		return
	if is_instance_valid(target):
		var to := target.global_position - n.global_position
		to.y = 0.0
		if to.length() > 0.05:
			n.rotation.y = atan2(to.x, to.z)
			var stop := target.global_position - to.normalized() * 1.1
			stop.y = n.global_position.y
			Star.dust(host, n.global_position + Vector3(0, 0.2, 0), Color(0.32, 0.28, 0.3), 14, 2.4)
			var dash := n.create_tween()
			dash.tween_property(n, "global_position", stop, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			await dash.finished
	var hits := maxi(cinder_combo_hits, 1)
	for k in hits:
		if not is_instance_valid(n) or _mgr() != m:
			return
		if not is_instance_valid(target):
			break
		var last := k == hits - 1
		n.call("stretch", 0.1)
		var at := _chest(target)
		Star.dust(host, at, Color(1.0, 0.55, 0.15), 30 if last else 14, 5.0 if last else 3.0)
		if last:
			_ring(host, target.global_position + Vector3(0, 0.2, 0), Color(1.0, 0.55, 0.15), 2.6, 0.4)
			_flash(host, at, Color(1.0, 0.55, 0.2), 5.0, 7.0)
		var away := target.global_position - n.global_position
		away.y = 0.0
		m.call("deal_damage", target, cinder_combo_hit_damage, "Fire", "creature_sootfist")
		if last and is_instance_valid(target):
			if away.length() > 0.01:
				m.call("push_enemy", target, away.normalized() * cinder_combo_knockback)
			m.call("stun_enemy", target, cinder_combo_stun_seconds)
		await get_tree().create_timer(maxf(cinder_combo_beat, 0.05), false).timeout
	_done_acting("sootfist")

func _bubble_tonic(m: Node, host: Node3D, p: Node3D, n: Node3D) -> void:
	if _tonic_left <= 0:
		_tonic_left = maxi(bubble_tonic_refills, 1)
	n.call("hop", 0.4, 0.4)
	_float(host, n.global_position + Vector3(0, 1.6, 0), "BUBBLE TONIC", Color(1.0, 0.62, 0.84))
	await _lob(host, n.global_position + Vector3(0, 0.9, 0), p, Color(1.0, 0.62, 0.84), 1.2, 0.4, 0.22)
	if not is_instance_valid(n) or not is_instance_valid(p) or _mgr() != m:
		return
	var at := p.global_position
	PlayerOvercharge.reset()
	_tonic_left -= 1
	_ring(host, at + Vector3(0, 0.9, 0), Color(1.0, 0.62, 0.84), 1.5, 0.5)
	_ring(host, at + Vector3(0, 0.2, 0), Color(0.45, 0.9, 0.85), 2.4, 0.6)
	Star.dust(host, at + Vector3(0, 1.0, 0), Color(0.6, 0.95, 0.9), 30, 3.2)
	_float(host, at + Vector3(0, 2.3, 0), "OVER CHARGE FULL", Color(0.6, 1.0, 0.9))
	var pal := _pal("jelliback")
	if _tonic_left > 0 and not pal.is_empty() and str(pal["state"]) == "act":
		pal["state"] = "follow" # it keeps walking with you until the next refill is spent
		pal["t"] = 0.0
	else:
		_done_acting("jelliback")

func _snack_share(m: Node, host: Node3D, p: Node3D, n: Node3D) -> void:
	n.call("crouch", 0.25)
	_float(host, n.global_position + Vector3(0, 1.8, 0), "SNACK SHARE", Color(0.75, 0.9, 0.4))
	await get_tree().create_timer(0.3, false).timeout
	if not is_instance_valid(n) or not is_instance_valid(p) or _mgr() != m:
		return
	n.call("hop", 0.3, 0.35)
	await _lob(host, n.global_position + Vector3(0, 0.9, 0), p, StimPacks.stim_color_pale(), 1.8, 0.5, 0.2)
	if not is_instance_valid(p) or _mgr() != m:
		return
	var got := StimPacks.add(maxi(snack_share_stim_packs, 1))
	var at := p.global_position
	_ring(host, at + Vector3(0, 0.9, 0), StimPacks.stim_color_pale(), 1.4, 0.5)
	Star.dust(host, at + Vector3(0, 1.1, 0), StimPacks.stim_color_pale(), 22, 2.6)
	if got > 0:
		_float(host, at + Vector3(0, 2.3, 0), "+%d HP STIM-PACK" % got, StimPacks.stim_color_pale())
	_done_acting("nibbloaf")

func _cold_snap(m: Node, host: Node3D, n: Node3D, target: Node3D) -> void:
	n.call("set_charge", true)
	_float(host, n.global_position + Vector3(0, 1.7, 0), "COLD SNAP", Color(0.7, 0.95, 1.0))
	await get_tree().create_timer(0.5, false).timeout
	if not is_instance_valid(n) or _mgr() != m:
		return
	n.call("set_charge", false)
	n.call("stretch", 0.16)
	if not is_instance_valid(target) or not (target in m.call("get_enemies")):
		var others := _near(m, n.global_position, cold_snap_range * 1.5)
		if others.is_empty():
			_done_acting("chillump")
			return
		target = _closest(others, n.global_position)
	var at := target.global_position
	var from := n.global_position
	for k in 5: # frost racing along the ground to its mark
		Star.dust(host, from.lerp(at, 0.2 * (k + 1)) + Vector3(0, 0.15, 0), Color(0.9, 0.97, 1.0), 8, 1.4)
	_ring(host, at + Vector3(0, 0.15, 0), Color(0.7, 0.95, 1.0), 2.2, 0.5)
	_flash(host, at + Vector3(0, 1.2, 0), Color(0.7, 0.9, 1.0), 4.0, 8.0)
	# an enemy that cannot be held (a boss) breaks out at once
	var held := not (m.has_method("control_immune") and bool(m.call("control_immune", target)))
	_ice_cage(host, target, cold_snap_stun_seconds if held else 0.45)
	m.call("deal_damage", target, cold_snap_damage, "Frozen", "creature_chillump")
	if is_instance_valid(target):
		m.call("stun_enemy", target, cold_snap_stun_seconds)
	_done_acting("chillump")

## A crown of ice shards that shoots up round `target`, holds for `seconds` and bursts.
func _ice_cage(host: Node3D, target: Node3D, seconds: float) -> void:
	var cage := Node3D.new()
	cage.name = "ColdSnapIce"
	host.add_child(cage)
	cage.global_position = target.global_position
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.72, 0.92, 1.0, 0.62)
	mat.roughness = 0.08
	mat.metallic_specular = 0.9
	mat.rim_enabled = true
	mat.rim = 0.9
	mat.rim_tint = 0.3
	mat.emission_enabled = true
	mat.emission = Color(0.35, 0.7, 1.0)
	mat.emission_energy_multiplier = 0.55
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in 9:
		var shard := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		var tall := rng.randf_range(0.9, 1.9) * (1.25 if i % 3 == 0 else 1.0)
		cm.top_radius = 0.0
		cm.bottom_radius = rng.randf_range(0.13, 0.24)
		cm.height = tall
		cm.radial_segments = 5
		cm.rings = 1
		shard.mesh = cm
		shard.material_override = mat
		shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var a := TAU * float(i) / 9.0 + rng.randf_range(-0.2, 0.2)
		var r := rng.randf_range(0.55, 0.95)
		var lean := rng.randf_range(0.12, 0.42)
		var holder := Node3D.new() # tilts the shard outward about its foot
		holder.position = Vector3(cos(a) * r, 0.0, sin(a) * r)
		holder.rotation = Vector3(sin(a) * lean, rng.randf_range(0.0, TAU), -cos(a) * lean)
		shard.position = Vector3(0, tall * 0.5, 0)
		holder.add_child(shard)
		holder.scale = Vector3(1.0, 0.02, 1.0)
		cage.add_child(holder)
		var up := holder.create_tween()
		up.tween_interval(0.02 * i)
		up.tween_property(holder, "scale:y", 1.0, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var tw := cage.create_tween()
	tw.tween_interval(maxf(seconds, 0.4))
	tw.tween_callback(func() -> void:
		if is_instance_valid(cage) and is_instance_valid(host):
			Star.dust(host, cage.global_position + Vector3(0, 0.9, 0), Color(0.85, 0.97, 1.0), 40, 5.0))
	tw.tween_property(cage, "scale", Vector3(1.25, 0.05, 1.25), 0.14)
	tw.tween_callback(cage.queue_free)

func _wisp_chase(m: Node, host: Node3D, n: Node3D, foes: Array) -> void:
	_float(host, n.global_position + Vector3(0, 1.9, 0), "WISP CHASE", Color(0.5, 1.0, 0.25))
	n.call("crouch", 0.3)
	await get_tree().create_timer(0.35, false).timeout
	if not is_instance_valid(n) or _mgr() != m:
		return
	n.call("hop", 0.45, 0.4)
	var from := n.global_position + Vector3(0, 0.9, 0)
	var live: Array = []
	for e in foes:
		if is_instance_valid(e) and e in m.call("get_enemies"):
			live.append(e)
	live.sort_custom(func(a, b) -> bool:
		return (a as Node3D).global_position.distance_squared_to(from) < (b as Node3D).global_position.distance_squared_to(from))
	for i in mini(maxi(wisp_chase_targets, 1), live.size()):
		var w := _make_wisp(host)
		w.global_position = from
		_wisps.append({"node": w, "target": live[i], "left": wisp_chase_seconds, "tick": wisp_chase_tick, "turn": TAU * i / 3.0})
	Star.dust(host, from, Color(0.5, 1.0, 0.25), 20, 3.0)
	_done_acting("wispaw")

## A small green flame: a bright core, a halo and a trail of sparks.
func _make_wisp(host: Node3D) -> Node3D:
	var w := Node3D.new()
	w.name = "Wisp"
	host.add_child(w)
	for k in 2:
		var mi := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2.ONE * (0.34 if k == 0 else 0.95)
		var mat := _soft_material(Color(0.85, 1.0, 0.6, 1.0) if k == 0 else Color(0.3, 1.0, 0.15, 0.5))
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		qm.material = mat
		mi.mesh = qm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		w.add_child(mi)
	var trail := CPUParticles3D.new()
	trail.amount = 18
	trail.lifetime = 0.6
	trail.local_coords = false
	trail.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	trail.emission_sphere_radius = 0.08
	trail.direction = Vector3.UP
	trail.spread = 25.0
	trail.gravity = Vector3(0, 1.6, 0)
	trail.initial_velocity_min = 0.2
	trail.initial_velocity_max = 0.7
	trail.scale_amount_min = 0.5
	trail.scale_amount_max = 1.1
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0)])
	trail.color_ramp = ramp
	var pq := QuadMesh.new()
	pq.size = Vector2(0.3, 0.3)
	var pm := _soft_material(Color(0.4, 1.0, 0.2, 0.8))
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	pm.vertex_color_use_as_albedo = true
	pq.material = pm
	trail.mesh = pq
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	w.add_child(trail)
	var l := OmniLight3D.new()
	l.light_color = Color(0.4, 1.0, 0.25)
	l.light_energy = 1.4
	l.omni_range = 3.2
	l.shadow_enabled = false
	w.add_child(l)
	return w

func _step_wisps(m: Node, host: Node3D, delta: float) -> void:
	if _wisps.is_empty():
		return
	var enemies: Array = m.call("get_enemies")
	for i in range(_wisps.size() - 1, -1, -1):
		var w: Dictionary = _wisps[i]
		var node = w["node"]
		if node == null or not is_instance_valid(node):
			_wisps.remove_at(i)
			continue
		var wn := node as Node3D
		w["left"] = float(w["left"]) - delta
		var t = w["target"]
		if t == null or not is_instance_valid(t) or not (t in enemies):
			t = null
			var best := wisp_chase_jump_range
			for e in enemies: # its enemy fell: hop to the next one in reach
				var d := (e as Node3D).global_position.distance_to(wn.global_position)
				if d <= best:
					best = d
					t = e
			w["target"] = t
		if t == null or float(w["left"]) <= 0.0:
			Star.dust(host, wn.global_position, Color(0.5, 1.0, 0.25), 10, 1.8)
			wn.queue_free()
			_wisps.remove_at(i)
			continue
		var tn := t as Node3D
		w["turn"] = float(w["turn"]) + delta * 3.4
		var a := float(w["turn"])
		var want := _chest(tn) + Vector3(cos(a) * 0.55, 0.25 + 0.2 * sin(a * 1.7), sin(a) * 0.55)
		wn.global_position = wn.global_position.lerp(want, clampf(delta * 7.0, 0.0, 1.0))
		if wn.global_position.distance_to(want) > 1.6:
			continue # still on its way there
		w["tick"] = float(w["tick"]) - delta
		if float(w["tick"]) <= 0.0:
			w["tick"] = wisp_chase_tick
			m.call("deal_damage", tn, wisp_chase_tick_damage, "Poison", "creature_wispaw")

# ---------------------------------------------------------------- shared effects

## A glowing mote thrown from `from` to Space Nomad on an arc `arc` metres high; returns when it lands.
func _lob(host: Node3D, from: Vector3, p: Node3D, col: Color, arc: float, time: float, size: float) -> void:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2.ONE * size * 2.4
	var mat := _soft_material(Color(col.r, col.g, col.b, 1.0))
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.material = mat
	mi.mesh = qm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(mi)
	mi.global_position = from
	var tw := mi.create_tween()
	tw.tween_method(func(u: float) -> void:
		if is_instance_valid(mi) and is_instance_valid(p):
			mi.global_position = from.lerp(p.global_position + Vector3(0, 1.1, 0), u) + Vector3(0, sin(u * PI) * arc, 0), 0.0, 1.0, time)
	tw.tween_callback(mi.queue_free)
	await get_tree().create_timer(time, false).timeout

## Unshaded additive material with a soft round falloff, for motes, wisps and sparks.
func _soft_material(col: Color) -> StandardMaterial3D:
	if _soft_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		_soft_tex = GradientTexture2D.new()
		_soft_tex.gradient = g
		_soft_tex.fill = GradientTexture2D.FILL_RADIAL
		_soft_tex.fill_from = Vector2(0.5, 0.5)
		_soft_tex.fill_to = Vector2(0.5, 0.0)
		_soft_tex.width = 48
		_soft_tex.height = 48
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = col
	mat.albedo_texture = _soft_tex
	return mat

## A flat ring that grows to `radius` and fades.
func _ring(host: Node3D, at: Vector3, col: Color, radius: float, time: float) -> void:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.9
	tm.outer_radius = 1.0
	tm.rings = 48
	tm.ring_segments = 6
	mi.mesh = tm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(col.r, col.g, col.b, 0.9) * 1.4
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(mi)
	mi.global_position = at
	mi.scale = Vector3(0.2, 0.25, 0.2)
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(radius, 0.4, radius), time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, time).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)

func _flash(host: Node3D, at: Vector3, col: Color, energy: float, reach: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = reach
	l.shadow_enabled = false
	host.add_child(l)
	l.global_position = at
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, 0.5)
	tw.tween_callback(l.queue_free)

func _float(host: Node3D, at: Vector3, text: String, col: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.font = _font
	l.font_size = 64
	l.pixel_size = 0.005
	l.modulate = col
	l.outline_size = 14
	l.outline_modulate = Color(0.02, 0.03, 0.05)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	host.add_child(l)
	l.global_position = at
	var tw := l.create_tween()
	tw.tween_property(l, "global_position:y", at.y + 0.8, 1.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.35).set_delay(0.65)
	tw.tween_callback(l.queue_free)
