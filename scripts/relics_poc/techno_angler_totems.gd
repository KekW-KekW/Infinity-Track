extends Node
## The Techno-Angler's five totems (boss set "techno_angler" in relic_defs.gd). One node, a child of the Relics autoload
## (relics_live.gd), so the totems work in every car. It only listens: Laser Light Blade hits arrive through
## Elements.blade_hit_landed, hits on Space Nomad through PlayerHealth.damage_filter (the filter that was already there
## is called first and its answer is respected). Enemies are moved, slowed, stunned and hurt only through the car's own
## totem manager (push_enemy / slow_enemy / stun_enemy / deal_damage), so bosses stay immune to control as usual.
##
##   taut_monofilament    melee hits tug smaller enemies toward you; heavy strikes also stagger
##   bulb_capacitor       a hit dodged right after starting a roll overcharges your next blade hit
##   deep_hangar_lantern  a warm light around you; enemies inside it are slowed
##   saltwater_conduit    Water-element blade hits leave an electrified puddle that ticks damage
##   hooked_pride         first strike on a full-HP enemy: a short speed + crit burst, then a cooldown

const PlayerHealth := preload("res://scripts/player_health.gd")
const RelicFx := preload("res://scripts/relics_poc/relic_fx.gd")
const RING_SHADER := "res://assets/fishing_car/shaders/water_ring.gdshader"
const CYAN := Color(0.3, 0.95, 1.0)

@export_group("Taut Monofilament")
## Pull toward the player, metres per second (dies away quickly).
@export var taut_monofilament_pull_strength: float = 4.0
## A blade hit of at least this much damage counts as a heavy strike.
@export var taut_monofilament_heavy_damage: float = 2.0
@export var taut_monofilament_heavy_stagger: float = 0.35

@export_group("Bulb Capacitor")
## Extra shock damage on the overcharged hit, as a share of that hit (0.35 = +35%).
@export var bulb_capacitor_bonus_damage: float = 0.35
## The hit must arrive within this many seconds of the roll starting.
@export var bulb_capacitor_dodge_window: float = 0.25
## How long the overcharge waits for a blade hit before it fizzles.
@export var bulb_capacitor_hold_seconds: float = 6.0

@export_group("Deep-Hangar Lantern")
@export var deep_hangar_lantern_radius: float = 9.0
## 0.2 = enemies inside the light move 20% slower.
@export var deep_hangar_lantern_slow: float = 0.2
@export var deep_hangar_lantern_color: Color = Color(1.0, 0.68, 0.32)
@export var deep_hangar_lantern_energy: float = 1.5

@export_group("Saltwater Conduit")
@export var saltwater_conduit_puddle_seconds: float = 3.0
@export var saltwater_conduit_puddle_dps: float = 5.0
## The design's damage figures are on a 100-point scale; blade hits here deal about 1. Real tick damage per second =
## saltwater_conduit_puddle_dps * this.
@export var saltwater_conduit_damage_scale: float = 0.1
@export var saltwater_conduit_puddle_radius: float = 1.6
@export var saltwater_conduit_tick: float = 0.5
@export var saltwater_conduit_max_puddles: int = 5

@export_group("Hooked Pride")
@export var hooked_pride_burst_seconds: float = 5.0
@export var hooked_pride_speed_bonus: float = 0.25
## Chance during the burst for a blade hit to strike twice.
@export var hooked_pride_crit_bonus: float = 0.15
@export var hooked_pride_cooldown: float = 20.0

var _prev_filter: Callable = Callable()
var _roll_started_msec: int = -100000
var _was_rolling: bool = false
var _charged_until_msec: int = 0
var _charge_fx: OmniLight3D
var _lantern: OmniLight3D
var _lantern_t: float = 0.0
var _puddles: Array = [] # {node, mat, at, left, tick}
var _pride_until_msec: int = 0
var _pride_ready_msec: int = 0
var _pride_player: Node
var _pride_base_speed: float = 0.0
var _own_hit: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	var el := get_node_or_null("/root/Elements")
	if el != null and el.has_signal("blade_hit_landed"):
		el.connect("blade_hit_landed", _on_blade_hit)
	_prev_filter = PlayerHealth.damage_filter
	PlayerHealth.damage_filter = _filter_damage

func _exit_tree() -> void:
	_end_pride()

func _mgr() -> Node:
	var live := get_parent()
	if live == null:
		return null
	var m = live.get("manager")
	return m as Node if m != null and is_instance_valid(m) else null

func _has(id: String) -> bool:
	var m := _mgr()
	return m != null and bool(m.call("has_relic", id))

func _player(m: Node) -> Node3D:
	var p = m.get("player")
	return p as Node3D if p != null and is_instance_valid(p) else null

func _host(m: Node) -> Node3D:
	var h = m.get("host")
	return h as Node3D if h != null and is_instance_valid(h) else null

# ---------------------------------------------------------------- hits on Space Nomad

func _filter_damage(amount: float) -> float:
	var out := amount
	if _prev_filter.is_valid():
		out = float(_prev_filter.call(amount))
	# Bulb Capacitor: this hit is being rolled through, and the roll only just began
	if amount > 0.0 and PlayerHealth.is_roll_invulnerable() and _has("bulb_capacitor"):
		if Time.get_ticks_msec() - _roll_started_msec <= int(bulb_capacitor_dodge_window * 1000.0):
			_charge()
	return out

func _charge() -> void:
	var m := _mgr()
	var p := _player(m) if m != null else null
	if p == null:
		return
	var fresh := Time.get_ticks_msec() >= _charged_until_msec
	_charged_until_msec = Time.get_ticks_msec() + int(bulb_capacitor_hold_seconds * 1000.0)
	if fresh:
		RelicFx.shock_ring(_host(m), p.global_position + Vector3(0, 0.08, 0), 1.6, CYAN, 0.4, 18.0)
		RelicFx.float_text(_host(m), p.global_position + Vector3(0, 2.1, 0), "OVERCHARGED", CYAN, 26)
	if _charge_fx == null or not is_instance_valid(_charge_fx):
		_charge_fx = OmniLight3D.new()
		_charge_fx.name = "BulbCapacitorGlow"
		_charge_fx.light_color = CYAN
		_charge_fx.omni_range = 3.0
		_charge_fx.shadow_enabled = false
		p.add_child(_charge_fx)
		_charge_fx.position = Vector3(0, 1.2, 0)

# ---------------------------------------------------------------- blade hits

func _on_blade_hit(target: Node, damage: float) -> void:
	if _own_hit:
		return
	var m := _mgr()
	var t := target as Node3D
	if m == null or t == null or not is_instance_valid(t) or bool(m.get("relics_poc_enabled")) == false:
		return
	var p := _player(m)
	if p == null:
		return
	var host := _host(m)
	var center: Vector3 = t.call("get_hit_center") if t.has_method("get_hit_center") else t.global_position
	if bool(m.call("has_relic", "taut_monofilament")):
		var toward := p.global_position - t.global_position
		toward.y = 0.0
		if m.has_method("_is_small") and bool(m.call("_is_small", t)) and toward.length() > 1.1:
			m.call("push_enemy", t, toward.normalized() * taut_monofilament_pull_strength)
			_line_fx(host, p.global_position + Vector3(0, 1.1, 0), center)
		if damage >= taut_monofilament_heavy_damage:
			m.call("stun_enemy", t, taut_monofilament_heavy_stagger)
	if bool(m.call("has_relic", "bulb_capacitor")) and Time.get_ticks_msec() < _charged_until_msec:
		_charged_until_msec = 0
		_deal(m, t, damage * bulb_capacitor_bonus_damage)
		RelicFx.burst(host, center, CYAN, 22, 5.0, -5.0, 0.4, 0.08)
		RelicFx.flash_light(host, center, CYAN, 5.0, 5.0, 0.3)
		RelicFx.float_text(host, center + Vector3(0, 0.6, 0), "SHOCK", CYAN, 24)
	if bool(m.call("has_relic", "saltwater_conduit")) and str(Elements.starting_weapon_element) == "Water":
		_add_puddle(host, Vector3(t.global_position.x, t.global_position.y + 0.05, t.global_position.z))
	if bool(m.call("has_relic", "hooked_pride")):
		var now := Time.get_ticks_msec()
		if now < _pride_until_msec:
			if randf() < hooked_pride_crit_bonus:
				_deal(m, t, damage)
				RelicFx.float_text(host, center + Vector3(0, 0.9, 0), "CRIT", Color(1.0, 0.8, 0.3), 26)
		elif now >= _pride_ready_msec and _was_full(m, t, damage):
			_start_pride(m, p)

## True when the hit that just landed was on an enemy at full health.
func _was_full(m: Node, t: Node3D, damage: float) -> bool:
	var mx = t.get("max_hp")
	if not (mx is float or mx is int):
		return false
	var before = m.get("hit_hp_before")
	var hp = t.get("hp")
	var b := float(before) if (before is float or before is int) and float(before) > 0.0 else (float(hp) + damage if (hp is float or hp is int) else 0.0)
	return b >= float(mx) - 0.001

func _deal(m: Node, t: Node3D, amount: float) -> void:
	if amount <= 0.0:
		return
	_own_hit = true
	m.call("deal_damage", t, amount, "", "")
	_own_hit = false

func _line_fx(host: Node3D, a: Vector3, b: Vector3) -> void:
	if host == null:
		return
	var mi := RelicFx.ribbon_new(host, RelicFx.glow_mat(Color(0.8, 1.0, 1.0), 2.5, 0.9, true))
	RelicFx.ribbon_set(mi, RelicFx.curve_points(a, b, 0.0, 0.0, 0.0, 8), 0.025)
	var tw := mi.create_tween()
	tw.tween_interval(0.14)
	tw.tween_callback(mi.queue_free)

# ---------------------------------------------------------------- Hooked Pride

func _start_pride(m: Node, p: Node3D) -> void:
	var now := Time.get_ticks_msec()
	_pride_until_msec = now + int(hooked_pride_burst_seconds * 1000.0)
	_pride_ready_msec = now + int(hooked_pride_cooldown * 1000.0)
	var sp = p.get("move_speed")
	if sp is float or sp is int:
		_pride_player = p
		_pride_base_speed = float(sp)
		p.set("move_speed", float(sp) * (1.0 + hooked_pride_speed_bonus))
	RelicFx.shock_ring(_host(m), p.global_position + Vector3(0, 0.08, 0), 1.8, Color(1.0, 0.8, 0.3), 0.45, 14.0)
	RelicFx.float_text(_host(m), p.global_position + Vector3(0, 2.1, 0), "HOOKED PRIDE", Color(1.0, 0.8, 0.3), 26)

func _end_pride() -> void:
	if _pride_player != null and is_instance_valid(_pride_player) and _pride_base_speed > 0.0:
		# hand back exactly what was added, so another speed change made meanwhile survives
		var now_speed := float(_pride_player.get("move_speed"))
		_pride_player.set("move_speed", now_speed - _pride_base_speed * hooked_pride_speed_bonus)
	_pride_player = null
	_pride_base_speed = 0.0

# ---------------------------------------------------------------- Saltwater Conduit

func _add_puddle(host: Node3D, at: Vector3) -> void:
	if host == null or not ResourceLoader.exists(RING_SHADER):
		return
	for pd in _puddles:
		if ((pd["at"] as Vector3) - at).length() < saltwater_conduit_puddle_radius * 0.7:
			pd["left"] = saltwater_conduit_puddle_seconds # refreshed, not stacked
			return
	if _puddles.size() >= saltwater_conduit_max_puddles:
		_drop_puddle(0)
	var mi := MeshInstance3D.new()
	mi.name = "SaltwaterPuddle"
	var pm := PlaneMesh.new()
	pm.size = Vector2.ONE * saltwater_conduit_puddle_radius * 2.2
	mi.mesh = pm
	var mat := ShaderMaterial.new()
	mat.shader = load(RING_SHADER)
	mat.set_shader_parameter("tint", CYAN)
	mat.set_shader_parameter("energy", 1.8)
	mat.set_shader_parameter("thickness", 0.5)
	mat.set_shader_parameter("progress", 0.55)
	mat.set_shader_parameter("crackle", 1.0)
	mat.set_shader_parameter("echo", 0.0)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(mi)
	mi.global_position = at
	_puddles.append({"node": mi, "mat": mat, "at": at, "left": saltwater_conduit_puddle_seconds, "tick": saltwater_conduit_tick})

func _drop_puddle(i: int) -> void:
	var n = _puddles[i]["node"]
	if n != null and is_instance_valid(n):
		(n as Node).queue_free()
	_puddles.remove_at(i)

func _step_puddles(m: Node, delta: float) -> void:
	for i in range(_puddles.size() - 1, -1, -1):
		var pd: Dictionary = _puddles[i]
		var n = pd["node"]
		if n == null or not is_instance_valid(n):
			_puddles.remove_at(i)
			continue
		pd["left"] = float(pd["left"]) - delta
		var left := float(pd["left"])
		if left <= 0.0:
			_drop_puddle(i)
			continue
		(pd["mat"] as ShaderMaterial).set_shader_parameter("energy", 1.8 * clampf(left / 0.8, 0.0, 1.0))
		pd["tick"] = float(pd["tick"]) - delta
		if float(pd["tick"]) <= 0.0 and m != null:
			pd["tick"] = saltwater_conduit_tick
			var at: Vector3 = pd["at"]
			for e in m.call("get_enemies"):
				var en := e as Node3D
				var d := en.global_position - at
				if Vector2(d.x, d.z).length() <= saltwater_conduit_puddle_radius and absf(d.y) < 2.0:
					_deal(m, en, saltwater_conduit_puddle_dps * saltwater_conduit_damage_scale * saltwater_conduit_tick)
					RelicFx.burst(_host(m), en.global_position + Vector3(0, 0.4, 0), CYAN, 6, 2.5, -4.0, 0.3, 0.05)

# ---------------------------------------------------------------- frame

func _process(delta: float) -> void:
	var m := _mgr()
	var p := _player(m) if m != null else null
	_step_puddles(m, delta)
	if _pride_player != null and (Time.get_ticks_msec() >= _pride_until_msec or not is_instance_valid(_pride_player)):
		_end_pride()
	if p == null:
		_lantern = null
		return
	var rolling := bool(p.get("is_rolling"))
	if rolling and not _was_rolling:
		_roll_started_msec = Time.get_ticks_msec()
	_was_rolling = rolling
	if _charge_fx != null and is_instance_valid(_charge_fx):
		if Time.get_ticks_msec() >= _charged_until_msec:
			_charge_fx.queue_free()
			_charge_fx = null
		else:
			_charge_fx.light_energy = 1.6 + 0.8 * sin(Time.get_ticks_msec() * 0.02)
	# Deep-Hangar Lantern
	var lit := bool(m.call("has_relic", "deep_hangar_lantern"))
	if lit and (_lantern == null or not is_instance_valid(_lantern)):
		_lantern = OmniLight3D.new()
		_lantern.name = "DeepHangarLanternLight"
		_lantern.shadow_enabled = false
		_lantern.omni_attenuation = 1.3
		p.add_child(_lantern)
		_lantern.position = Vector3(0.0, 1.9, 0.0)
	elif not lit and _lantern != null and is_instance_valid(_lantern):
		_lantern.queue_free()
		_lantern = null
	if lit and _lantern != null:
		_lantern.light_color = deep_hangar_lantern_color
		_lantern.omni_range = deep_hangar_lantern_radius
		_lantern.light_energy = deep_hangar_lantern_energy * (1.0 + 0.06 * sin(Time.get_ticks_msec() * 0.011) + 0.04 * sin(Time.get_ticks_msec() * 0.027))
		_lantern_t -= delta
		if _lantern_t <= 0.0:
			_lantern_t = 0.25
			for e in m.call("get_enemies"):
				var en := e as Node3D
				if en.global_position.distance_to(p.global_position) <= deep_hangar_lantern_radius:
					m.call("slow_enemy", en, 1.0 - clampf(deep_hangar_lantern_slow, 0.0, 0.95), 0.4)
