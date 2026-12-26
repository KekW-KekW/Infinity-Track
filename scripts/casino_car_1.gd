extends "res://scripts/car_base.gd"
## Casino Car (casino_car_1): a retro-futuristic rail parlor car built from two reference pictures (a top-down plan and a wide
## view). Entrance airlock at the back (+z), EXIT bulkhead at the front (-z). Curved wood-and-brass ribbed vault with skylights onto
## a starry night, crimson drapes at the rain-streaked windows, brass sconces and lanterns, cyan and magenta neon along the upper
## trim, a crimson patterned carpet, tufted leather booths behind brass rails, cocktail tables, potted plants and chip emblems.
## The room is scripts/casino_parlor.gd, the tables scripts/casino_tables.gd, the people scripts/casino_crowd.gd + casino_npc.gd.
## Data Chips only -- no real money. ONE blackjack table (top-left of the plan, a robot dealer behind it) and ONE roulette table
## (centre, a croupier at the wheel). Walk up to the table you want and press E: that table opens only its own game. Type the exact
## number of Data Chips to wager (clamped to casino_min_bet .. min(casino_max_bet, your chips)) and play:
##   BLACKJACK TABLE: DEAL, then HIT / STAND / DOUBLE (only when you can afford it). Win pays wager x blackjack_payout_multiplier
##                (total returned, stake included); a natural 21 pays wager x blackjack_natural_multiplier; a push returns the wager.
##   ROULETTE TABLE:  pick RED or BLACK; you win with chance red_black_win_chance and a win pays wager x roulette_payout_multiplier.
## The top-right DATA CHIPS counter pulses on every win and flashes red on every loss. EXIT unlocks once a round has finished,
## or by choosing CASH OUT & EXIT at a table; the EXIT bulkhead doors then slide open.
## NPC gamblers play their own rounds; despair_gambler_trigger_time seconds in, one of them loses everything and takes his own
## life (a brief, bloodless scene: one gunshot, a flash, a collapse; the room goes quiet). It never affects the player's game.
## Tune from the Inspector (group Casino): casino_car_scale, casino_min_bet, casino_max_bet, roulette_payout_multiplier,
## blackjack_payout_multiplier, blackjack_natural_multiplier, red_black_win_chance, table_interact_range, casino_neon_intensity,
## casino_npc_count, despair_gambler_trigger_time.

@export_group("Casino")
## Scales the whole car (room, tables, people) around the centre of the floor.
@export_range(0.6, 2.0, 0.05) var casino_car_scale: float = 1.0
## Smallest wager in Data Chips.
@export var casino_min_bet: int = 1
## Largest wager in Data Chips (also limited by what you carry).
@export var casino_max_bet: int = 100
## Roulette (Red or Black) win: total chips returned = wager x this.
@export var roulette_payout_multiplier: float = 2.0
## Blackjack win: total chips returned = wager x this (2.0 = even money).
@export var blackjack_payout_multiplier: float = 2.0
## Blackjack natural 21 on the first two cards: total returned = wager x this.
@export var blackjack_natural_multiplier: float = 2.5
## Chance (0-1) that a Red or Black round is a win.
@export_range(0.0, 1.0, 0.01) var red_black_win_chance: float = 0.48
## Distance (m) from the table at which E opens it.
@export var table_interact_range: float = 3.6
## Brightness of every neon tube and neon glow light (1 = as designed, 0 = off).
@export_range(0.0, 3.0, 0.05) var casino_neon_intensity: float = 1.0
## How many NPC gamblers are in the car (the dealer and the croupier are always there). 0 = none, which also skips the despair scene.
@export_range(0, 12) var casino_npc_count: int = 8
## Seconds after entering the car before the despairing gambler's last bet (it waits while you have a table open).
@export var despair_gambler_trigger_time: float = 120.0
## Seconds after entering when every gambler stands silently and collapses (replaces the despair scene; 0 = off, keeps the despair scene).
@export var gambler_collapse_time: float = 0.0

const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")
const CheatState := preload("res://scripts/cheats.gd")
const Parlor := preload("res://scripts/casino_parlor.gd")
const Tables := preload("res://scripts/casino_tables.gd")
const Crowd := preload("res://scripts/casino_crowd.gd")
const Prints := preload("res://scripts/casino_prints.gd")
const Mats := preload("res://scripts/casino_materials.gd")
const SIGN_FONT_PATH := "res://fonts/Jet brain mono/ttf/JetBrainsMono-Bold.ttf"
const CYAN := Color(0.3, 1.8, 2.2)
const GOLD := Color(2.3, 1.7, 0.4)
const MAGENTA := Color(2.2, 0.35, 1.9)
const RANKS := ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
const SUITS := ["S", "H", "D", "C"]
## Hall-space spots the E prompt measures from (scaled in _build_world).
const BLACKJACK_SPOT := Vector3(-3.2, 0.0, 5.5)
const ROULETTE_SPOT := Vector3(0.9, 0.0, -3.6)
const START_SPOT := Vector3(0.0, 0.05, 10.2)

var BLACKJACK_POS := BLACKJACK_SPOT # the one blackjack table (world, scaled)
var ROULETTE_POS := ROULETTE_SPOT # the one roulette (red or black) table (world, scaled)

# ---- round state (kept in plain vars so a test can drive it) ----
var rounds_played: int = 0
var ui_open: bool = false
var mode: int = 0 # 0 none, 1 blackjack, 2 red/black
var bj_phase: String = "idle" # idle / playing
var bj_deck: Array[int] = []
var bj_player: Array[int] = []
var bj_dealer: Array[int] = []
var bj_wager: int = 0
var last_result: String = ""
var _rng := RandomNumberGenerator.new()

# ---- UI nodes ----
var ui_root: Control
var ui_chips_label: Label
var ui_wager_edit: LineEdit
var ui_hint_label: Label
var ui_game_box: VBoxContainer
var ui_dealer_label: Label
var ui_player_label: Label
var ui_result_label: Label
var ui_btn_deal: Button
var ui_btn_hit: Button
var ui_btn_stand: Button
var ui_btn_double: Button
var ui_btn_red: Button
var ui_btn_black: Button
var ui_btn_exit: Button
var ui_title_label: Label
var _near_game: int = 0 # 0 none, 1 at blackjack table, 2 at roulette table

# ---- world ----
var hall: Node3D
var parlor: Parlor
var tables: Tables
var crowd: Crowd
var prints: Prints
var exit_title: Label3D
var _sign_font: Font
var _neon_lights: Array = [] # [light, base energy]

@export_group("Graphics Pass")
## Master switch and quality tier (0 off, 1 low, 2 medium, 3 high) for the whole Graphics Pass on this car (graphics_kit.gd).
@export var graphics_pass_enabled: bool = true
@export_range(0, 3) var graphics_quality_tier: int = 2
@export_range(0.0, 1.0, 0.01) var color_grade_strength: float = 0.7
@export_range(0.0, 1.5, 0.05) var god_ray_strength: float = 0.6
@export_range(0.0, 2.0, 0.05) var foliage_density: float = 1.0
@export_range(0.0, 2.0, 0.05) var procedural_detail_density: float = 1.0
@export_range(0.0, 2.0, 0.05) var ambient_particle_amount: float = 1.0
@export_range(0.0, 3.0, 0.05) var volumetric_fog_scale: float = 1.0
@export_range(0.0, 1.0, 0.01) var enemy_rim_strength: float = 0.5
@export_range(0.0, 1.0, 0.01) var enemy_sss_strength: float = 0.3
@export_range(0.5, 3.0, 0.05) var enemy_emissive_scale: float = 1.3
@export_range(0.0, 1.0, 0.01) var enemy_particle_amount: float = 0.5
@export_range(0.0, 1.5, 0.05) var bloom_cap_on_telegraphs: float = 0.4

func _init() -> void:
	car_element = "None"
	car_display_name = "ENTERING: CASINO CAR"

func _init_theme() -> void:
	car_title = "CASINO"
	accent = MAGENTA
	sky_top = Color(0.02, 0.03, 0.08)
	sky_horizon = Color(0.08, 0.06, 0.14)
	fog_color = Color(0.3, 0.12, 0.14)
	fog_density = 0.004
	light_color = Color(1.0, 0.75, 0.6)
	light_energy = 0.3
	ambient_energy = 0.55
	wall_color = Color(0.3, 0.06, 0.09)
	floor_color = Color(0.12, 0.02, 0.05)
	hit_text_color = Color(1.0, 0.8, 0.3)

func _start_prompt() -> String:
	return "WALK TO THE BLACKJACK OR ROULETTE TABLE AND PRESS E // DATA CHIPS ONLY"

func _counter_text() -> String:
	return _helper("EXIT LOCKED // PLAY ONE ROUND OR CASH OUT AT THE TABLE", "EXIT LOCKED")

# ---------------------------------------------------------------- environment

## Night outside the skylights (sky shader), warm interior ambience, glow for the neon, SSAO for the panelling.
func _build_environment() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	sky.sky_material = Mats.sky_mat()
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.3, 0.28)
	env.ambient_light_energy = 0.32
	env.reflected_light_source = Environment.REFLECTION_SOURCE_BG
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.ssao_enabled = true
	env.ssao_radius = 0.9
	env.ssao_intensity = 1.6
	env.fog_enabled = true
	env.fog_light_color = Color(0.28, 0.12, 0.14)
	env.fog_density = 0.004
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	# moonlight through the skylights
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-62.0, -28.0, 0.0)
	key.light_color = Color(0.55, 0.65, 1.0)
	key.light_energy = 0.22
	key.shadow_enabled = true
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	key.directional_shadow_max_distance = 30.0
	add_child(key)

func _add_label3d(parent: Node, text: String, pos: Vector3, col: Color, size: int, pixel: float) -> Label3D:
	var l: Label3D = super(parent, text, pos, col, size, pixel)
	if _font() != null:
		l.font = _font()
	return l

func _font() -> Font:
	if _sign_font == null and ResourceLoader.exists(SIGN_FONT_PATH):
		_sign_font = load(SIGN_FONT_PATH) as Font
	return _sign_font

# ---------------------------------------------------------------- world

func _build_world() -> void:
	_rng.randomize()
	var s := casino_car_scale
	BLACKJACK_POS = BLACKJACK_SPOT * s
	ROULETTE_POS = ROULETTE_SPOT * s
	player_start = Vector3(START_SPOT.x * s, START_SPOT.y, START_SPOT.z * s)
	hall = Node3D.new()
	hall.name = "Parlor"
	hall.scale = Vector3.ONE * s
	world_root.add_child(hall)
	prints = Prints.new(self)
	parlor = Parlor.new()
	parlor.build(self, hall, _font())
	tables = Tables.new()
	tables.name = "Tables"
	hall.add_child(tables)
	tables.build(prints, _font())
	crowd = Crowd.new()
	crowd.name = "Crowd"
	hall.add_child(crowd)
	for zc: float in [7.0, -2.0, -9.0]:
		var probe := ReflectionProbe.new()
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		probe.box_projection = true
		probe.interior = true
		probe.size = Vector3(Parlor.HW * 2.0, 6.2, 8.5)
		probe.position = Vector3(0.0, 3.1, zc)
		probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
		hall.add_child(probe)
	_apply_neon()

## casino_neon_intensity: every neon tube material and every neon glow light.
func _apply_neon() -> void:
	Mats.set_neon(casino_neon_intensity)
	if _neon_lights.is_empty():
		for l: Light3D in parlor.lights_neon + tables.sign_lights:
			_neon_lights.append([l, l.light_energy])
	for row: Array in _neon_lights:
		var l: Light3D = row[0]
		if is_instance_valid(l):
			l.light_energy = float(row[1]) * casino_neon_intensity

## The EXIT is the steel bulkhead at the front of the parlor: its lightbox says EXIT, a line under it says LOCKED / LEAVE THE
## CASINO, a blocker fills the doorway until a round is played, then the two leaves slide into the wall. The trigger sits in the
## airlock behind the doors, so walking through them leaves the car.
func _build_exit() -> void:
	var s := casino_car_scale
	exit_title = parlor.exit_sign_label
	if exit_title != null:
		exit_title.modulate = Color(3.0, 0.35, 0.25)
	exit_sub_label = Label3D.new()
	exit_sub_label.name = "ExitSub"
	exit_sub_label.position = Vector3(0.0, Parlor.DOOR_H + 0.47, -Parlor.ZE + 0.3)
	exit_sub_label.pixel_size = 0.0021
	exit_sub_label.font_size = 44
	exit_sub_label.modulate = Color(2.2, 1.5, 0.5)
	exit_sub_label.text = "LOCKED"
	if _font() != null:
		exit_sub_label.font = _font()
	hall.add_child(exit_sub_label)
	exit_trigger = Area3D.new()
	exit_trigger.name = "ExitTrigger"
	exit_trigger.position = Vector3(0.0, 1.4, -(Parlor.ZE + 2.6)) * s
	var tcs := CollisionShape3D.new()
	var tsh := BoxShape3D.new()
	tsh.size = Vector3(Parlor.VEST_HW * 2.0, 2.8, 2.4) * s
	tcs.shape = tsh
	exit_trigger.add_child(tcs)
	add_child(exit_trigger)
	exit_blocker = StaticBody3D.new()
	exit_blocker.name = "ExitBlocker"
	var bcs := CollisionShape3D.new()
	var bsh := BoxShape3D.new()
	bsh.size = Vector3(Parlor.DOOR_HW * 2.0, Parlor.DOOR_H, 0.4) * s
	bcs.shape = bsh
	exit_blocker.add_child(bcs)
	exit_blocker.position = Vector3(0.0, Parlor.DOOR_H * 0.5, -(Parlor.ZE + 0.4)) * s
	add_child(exit_blocker)

func _unlock_exit() -> void:
	if not exit_locked:
		return
	exit_locked = false
	if exit_blocker != null:
		exit_blocker.queue_free()
		exit_blocker = null
	if exit_title != null:
		exit_title.modulate = Color(0.45, 2.6, 0.9)
	parlor.open_exit(self)
	_set_prompt("WALK THROUGH THE EXIT DOORS")
	_show_banner("EXIT UNLOCKED")
	_update_counter()

func _hidden_chest_pos() -> Vector3:
	return Vector3(6.0, 0.0, -4.7) * casino_car_scale

func _spawn_hidden_chest() -> void:
	var s := casino_car_scale
	HiddenChest.spawn(self, _hidden_chest_pos(), -PI * 0.5, Rect2(-6.2 * s, -11.0 * s, 12.4 * s, 22.0 * s))

func _enemy_bounds() -> Rect2:
	var s := casino_car_scale
	return Rect2(-6.0 * s, -11.0 * s, 12.0 * s, 22.0 * s)

func _post_build() -> void:
	if player != null:
		player.global_position = player_start
	crowd.player_busy = func() -> bool: return ui_open
	crowd.start(tables, parlor, hall, casino_npc_count, despair_gambler_trigger_time, gambler_collapse_time)
	_finish_prints()
	_graphics_pass.call_deferred()

## The printed felt, wheel and cards are drawn into viewports on the first frame, then kept as plain textures.
func _finish_prints() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	if prints != null:
		prints.finalize()

func _process_car(delta: float) -> void:
	if parlor != null and parlor.clock_hand_m != null:
		parlor.clock_hand_m.rotation.z -= TAU / 3600.0 * delta
		parlor.clock_hand_h.rotation.z -= TAU / 43200.0 * delta
	_process_tables()

# ---------------------------------------------------------------- per-frame

## Which table the player stands at: 1 = blackjack, 2 = roulette (red or black), 0 = none.
func nearest_game() -> int:
	var p := Vector2(player.global_position.x, player.global_position.z)
	var db := (p - Vector2(BLACKJACK_POS.x, BLACKJACK_POS.z)).length()
	var dr := (p - Vector2(ROULETTE_POS.x, ROULETTE_POS.z)).length()
	if db <= table_interact_range and db <= dr:
		return 1
	if dr <= table_interact_range:
		return 2
	return 0

func _process_tables() -> void:
	if ui_open:
		return
	var g := nearest_game()
	if g != _near_game:
		_near_game = g
		if g == 0:
			_set_prompt(_start_prompt() if exit_locked else "WALK THROUGH THE EXIT DOORS")
		else:
			var gname := "BLACKJACK" if g == 1 else "ROULETTE"
			_set_key_prompt("PRESS E TO PLAY %s" % gname)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_E and not ui_open and _near_game != 0 and not is_exiting and not PlayerHealth.is_dead and player != null and bool(player.get("controls_enabled")):
			open_table(_near_game)
			get_viewport().set_input_as_handled()
			return
	super._unhandled_input(event)

# ---------------------------------------------------------------- wager / payouts (pure rules)

## Largest wager currently allowed, 0 when the player cannot afford casino_min_bet.
func max_allowed_wager() -> int:
	var cap := mini(maxi(casino_max_bet, casino_min_bet), DataChips.balance)
	return cap if cap >= casino_min_bet else 0

## Clamps a typed wager into casino_min_bet .. min(casino_max_bet, DATA CHIPS); 0 = cannot play.
func clamp_wager(v: int) -> int:
	var cap := max_allowed_wager()
	if cap <= 0:
		return 0
	return clampi(v, casino_min_bet, cap)

static func card_value_rank(card: int) -> int:
	return card % 13

static func hand_value(cards: Array) -> int:
	var total := 0
	var aces := 0
	for c in cards:
		var r := int(c) % 13
		if r == 0:
			aces += 1
			total += 11
		elif r >= 9:
			total += 10
		else:
			total += r + 1
	while total > 21 and aces > 0:
		total -= 10
		aces -= 1
	return total

static func is_natural(cards: Array) -> bool:
	return cards.size() == 2 and hand_value(cards) == 21

static func card_text(card: int) -> String:
	return "%s%s" % [RANKS[card % 13], SUITS[(card / 13) % 4]]

static func hand_text(cards: Array, hide_second: bool = false) -> String:
	var parts: Array[String] = []
	for i in cards.size():
		parts.append("??" if (hide_second and i == 1) else card_text(int(cards[i])))
	return " ".join(parts)

func _new_deck() -> void:
	bj_deck.clear()
	for i in 52:
		bj_deck.append(i)
	for i in range(bj_deck.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var t := bj_deck[i]
		bj_deck[i] = bj_deck[j]
		bj_deck[j] = t

func _draw() -> int:
	if bj_deck.is_empty():
		_new_deck()
	return bj_deck.pop_back()

func _payout(amount: float) -> void:
	DataChips.add(int(round(amount)))

func _finish_round(text: String, won: bool, lost: bool) -> void:
	last_result = text
	rounds_played += 1
	if ui_result_label != null:
		ui_result_label.text = text
		ui_result_label.add_theme_color_override("font_color", Color(0.4, 1.0, 0.6) if won else (Color(1.0, 0.4, 0.4) if lost else Color(1.0, 0.9, 0.5)))
	if lost:
		_pulse_chips(false)
	_show_banner(text)
	_unlock_exit()
	_refresh_ui()

## Pulses the top-right DATA CHIPS counter. health_hud.gd already pulses gains by itself; losses pulse it red here.
func _pulse_chips(gain: bool) -> void:
	if health_hud == null:
		return
	var box = health_hud.get("_chips_box")
	var lab = health_hud.get("_chips_label")
	if box is Control:
		(box as Control).pivot_offset = (box as Control).size * 0.5
		(box as Control).scale = Vector2.ONE * (1.25 if gain else 0.85)
		create_tween().tween_property(box, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if lab is Label and not gain:
		(lab as Label).add_theme_color_override("font_color", Color(1.0, 0.3, 0.3))
		create_tween().tween_property(lab, "theme_override_colors/font_color", Color(0.55, 1.0, 1.0), 0.6)

# ---------------------------------------------------------------- Red or Black

## Plays one Red or Black round. `pick` = "RED" / "BLACK". `roll` < 0 draws a fresh random roll (tests pass 0..1).
## Returns {"ok", "wager", "win", "result", "payout"}.
func play_red_black(pick: String, wager_in: int, roll: float = -1.0) -> Dictionary:
	var wager := clamp_wager(wager_in)
	if wager <= 0 or not DataChips.spend(wager):
		return {"ok": false, "wager": 0, "win": false, "result": "", "payout": 0}
	var r := _rng.randf() if roll < 0.0 else roll
	var win := r < red_black_win_chance or CheatState.cheat_lucky # Lucky cheat: always a win
	var other := "BLACK" if pick == "RED" else "RED"
	var result := pick if win else other
	if crowd != null:
		crowd.player_spin(result)
	var pay := 0
	if win:
		pay = int(round(wager * roulette_payout_multiplier))
		DataChips.add(pay)
	_finish_round("%s! BALL LANDS %s  +%d" % ["YOU WIN", result, pay - wager] if win else "YOU LOSE // BALL LANDS %s  -%d" % [result, wager], win, not win)
	return {"ok": true, "wager": wager, "win": win, "result": result, "payout": pay}

# ---------------------------------------------------------------- Blackjack

## Starts a hand: spends the wager, deals 2 + 2. A natural resolves immediately. Returns false if the wager could not be placed.
func blackjack_deal(wager_in: int) -> bool:
	if bj_phase == "playing":
		return false
	var wager := clamp_wager(wager_in)
	if wager <= 0 or not DataChips.spend(wager):
		return false
	_new_deck()
	bj_wager = wager
	bj_player = [_draw(), _draw()] as Array[int]
	bj_dealer = [_draw(), _draw()] as Array[int]
	if CheatState.cheat_lucky: # Lucky cheat: always win -- deal a natural 21 against a plain 17
		bj_player = [0, 12] as Array[int]
		bj_dealer = [9, 6] as Array[int]
	bj_phase = "playing"
	last_result = ""
	if is_natural(bj_player):
		if is_natural(bj_dealer):
			_bj_resolve("PUSH // BOTH HAVE 21")
		else:
			_bj_resolve("BLACKJACK!")
	else:
		_refresh_ui()
	return true

func blackjack_hit() -> void:
	if bj_phase != "playing":
		return
	bj_player.append(_draw())
	var v := hand_value(bj_player)
	if v > 21:
		_bj_resolve("BUST")
	elif v == 21:
		blackjack_stand()
	else:
		_refresh_ui()

func blackjack_can_double() -> bool:
	return bj_phase == "playing" and bj_player.size() == 2 and DataChips.balance >= bj_wager

func blackjack_double() -> void:
	if not blackjack_can_double():
		return
	DataChips.spend(bj_wager)
	bj_wager *= 2
	bj_player.append(_draw())
	if hand_value(bj_player) > 21:
		_bj_resolve("BUST")
	else:
		blackjack_stand()

func blackjack_stand() -> void:
	if bj_phase != "playing":
		return
	while hand_value(bj_dealer) < 17:
		bj_dealer.append(_draw())
	_bj_resolve("")

## Settles the hand. `forced` = a pre-decided outcome label (natural / push / bust), "" = compare with the dealer.
func _bj_resolve(forced: String) -> void:
	bj_phase = "idle"
	var pv := hand_value(bj_player)
	var dv := hand_value(bj_dealer)
	var w := bj_wager
	var text := ""
	var won := false
	var lost := false
	if forced == "BLACKJACK!":
		var pay := int(round(w * blackjack_natural_multiplier))
		_payout(pay)
		text = "BLACKJACK! +%d" % (pay - w)
		won = true
	elif forced.begins_with("PUSH"):
		_payout(w)
		text = "PUSH // WAGER RETURNED"
	elif forced == "BUST":
		text = "BUST (%d) // -%d" % [pv, w]
		lost = true
	elif dv > 21 or pv > dv:
		var pay2 := int(round(w * blackjack_payout_multiplier))
		_payout(pay2)
		text = "YOU WIN %d vs %d // +%d" % [pv, dv, pay2 - w]
		won = true
	elif pv == dv:
		_payout(w)
		text = "PUSH %d // WAGER RETURNED" % pv
	else:
		text = "DEALER WINS %d vs %d // -%d" % [dv, pv, w]
		lost = true
	_finish_round(text, won, lost)

# ---------------------------------------------------------------- table UI

func open_table(game: int = 1) -> void:
	if ui_root == null:
		_build_ui()
	ui_open = true
	_set_mode(game, true)
	ui_root.visible = true
	if player != null and player.has_method("set_controls_enabled"):
		player.call("set_controls_enabled", false, false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if ui_wager_edit.text == "":
		ui_wager_edit.text = str(clamp_wager(casino_min_bet))
	_refresh_ui()

func close_table() -> void:
	if ui_root != null:
		ui_root.visible = false
	ui_open = false
	_near_game = 0
	if bj_phase == "playing":
		blackjack_stand() # leaving mid-hand stands the hand (no free walk-aways)
	if player != null and not is_exiting and player.has_method("set_controls_enabled") and not PlayerHealth.is_dead:
		player.call("set_controls_enabled", true, DisplayServer.get_name() != "headless")

func _ui_label(text: String, size: int, col: Color, parent: Node) -> Label:
	var l := Label.new()
	l.text = text
	if project_font != null:
		l.add_theme_font_override("font", project_font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func _ui_button(text: String, parent: Node, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	if project_font != null:
		b.add_theme_font_override("font", project_font)
	b.add_theme_font_size_override("font_size", 22)
	b.custom_minimum_size = Vector2(150.0, 46.0)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "CasinoUI"
	layer.layer = 20
	add_child(layer)
	ui_root = Control.new()
	ui_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_root.mouse_filter = Control.MOUSE_FILTER_STOP
	ui_root.visible = false
	layer.add_child(ui_root)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.0, 0.06, 0.78)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.add_child(dim)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(820.0, 560.0)
	panel.offset_left = -410.0
	panel.offset_right = 410.0
	panel.offset_top = -280.0
	panel.offset_bottom = 280.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.02, 0.14, 0.97)
	sb.border_color = Color(1.0, 0.75, 0.2)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(20.0)
	panel.add_theme_stylebox_override("panel", sb)
	ui_root.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)
	ui_title_label = _ui_label("CASINO // DATA CHIPS ONLY", 34, Color(1.0, 0.8, 0.3), vb)
	ui_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ui_chips_label = _ui_label("DATA CHIPS: 0", 26, Color(0.55, 1.0, 1.0), vb)
	ui_chips_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var wr := HBoxContainer.new()
	wr.add_theme_constant_override("separation", 12)
	vb.add_child(wr)
	_ui_label("WAGER", 24, Color(1, 1, 1), wr)
	ui_wager_edit = LineEdit.new()
	ui_wager_edit.custom_minimum_size = Vector2(180.0, 44.0)
	ui_wager_edit.max_length = 9
	ui_wager_edit.placeholder_text = "TYPE CHIPS"
	if project_font != null:
		ui_wager_edit.add_theme_font_override("font", project_font)
	ui_wager_edit.add_theme_font_size_override("font_size", 26)
	ui_wager_edit.text_changed.connect(_on_wager_text_changed)
	ui_wager_edit.text_submitted.connect(func(_t: String) -> void: _normalize_wager())
	ui_wager_edit.focus_exited.connect(_normalize_wager)
	wr.add_child(ui_wager_edit)
	_ui_button("MIN", wr, func() -> void: _set_wager(casino_min_bet)).custom_minimum_size = Vector2(90.0, 44.0)
	_ui_button("MAX", wr, func() -> void: _set_wager(max_allowed_wager())).custom_minimum_size = Vector2(90.0, 44.0)
	ui_hint_label = _ui_label("", 18, Color(0.8, 0.7, 0.9), wr)
	ui_game_box = VBoxContainer.new()
	ui_game_box.add_theme_constant_override("separation", 8)
	ui_game_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(ui_game_box)
	ui_dealer_label = _ui_label("", 26, Color(1.0, 0.7, 0.9), ui_game_box)
	ui_player_label = _ui_label("", 26, Color(0.7, 1.0, 0.9), ui_game_box)
	var br := HBoxContainer.new()
	br.add_theme_constant_override("separation", 12)
	ui_game_box.add_child(br)
	ui_btn_deal = _ui_button("DEAL", br, func() -> void: _on_deal())
	ui_btn_hit = _ui_button("HIT", br, func() -> void: _on_hit())
	ui_btn_stand = _ui_button("STAND", br, func() -> void: _on_stand())
	ui_btn_double = _ui_button("DOUBLE", br, func() -> void: _on_double())
	ui_btn_red = _ui_button("RED", br, func() -> void: _on_rb("RED"))
	ui_btn_black = _ui_button("BLACK", br, func() -> void: _on_rb("BLACK"))
	ui_btn_red.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
	ui_result_label = _ui_label("", 28, Color(1.0, 0.9, 0.5), vb)
	ui_result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var fr := HBoxContainer.new()
	fr.add_theme_constant_override("separation", 12)
	fr.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(fr)
	_ui_button("LEAVE TABLE", fr, close_table)
	ui_btn_exit = _ui_button("CASH OUT & EXIT", fr, _on_cash_out)
	ui_btn_exit.custom_minimum_size = Vector2(260.0, 46.0)

func _on_wager_text_changed(t: String) -> void:
	var digits := ""
	for ch in t:
		if ch >= "0" and ch <= "9":
			digits += ch
	if digits != t:
		ui_wager_edit.text = digits
		ui_wager_edit.caret_column = digits.length()

func _typed_wager() -> int:
	return int(ui_wager_edit.text) if ui_wager_edit != null and ui_wager_edit.text.is_valid_int() else 0

func _normalize_wager() -> void:
	if ui_wager_edit == null or bj_phase == "playing":
		return
	_set_wager(_typed_wager())

func _set_wager(v: int) -> void:
	var w := clamp_wager(v)
	ui_wager_edit.text = str(w) if w > 0 else ""
	_refresh_ui()

func _set_mode(m: int, force: bool = false) -> void:
	if bj_phase == "playing" and not force:
		return
	mode = m
	last_result = ""
	if ui_result_label != null:
		ui_result_label.text = "BLACKJACK // DEAL TO BEGIN" if m == 1 else "ROULETTE // PICK A COLOUR"
	if ui_title_label != null:
		ui_title_label.text = "BLACKJACK TABLE // DATA CHIPS ONLY" if m == 1 else "ROULETTE // DATA CHIPS ONLY"
	_refresh_ui()

func _on_deal() -> void:
	_normalize_wager()
	if not blackjack_deal(_typed_wager()):
		ui_result_label.text = "NEED %d DATA CHIPS TO PLAY" % casino_min_bet
		_refresh_ui()

func _on_hit() -> void:
	blackjack_hit()

func _on_stand() -> void:
	blackjack_stand()

func _on_double() -> void:
	blackjack_double()

func _on_rb(pick: String) -> void:
	_normalize_wager()
	var r := play_red_black(pick, _typed_wager())
	if not bool(r["ok"]):
		ui_result_label.text = "NEED %d DATA CHIPS TO PLAY" % casino_min_bet
	_refresh_ui()

func _on_cash_out() -> void:
	if bj_phase == "playing":
		return
	_unlock_exit()
	close_table()

func _refresh_ui() -> void:
	if ui_root == null:
		return
	ui_chips_label.text = "DATA CHIPS: %d" % DataChips.balance
	var cap := max_allowed_wager()
	ui_hint_label.text = ("%d - %d" % [casino_min_bet, cap]) if cap > 0 else "NEED %d+" % casino_min_bet
	var playing := bj_phase == "playing"
	ui_wager_edit.editable = not playing
	ui_btn_exit.disabled = playing
	ui_game_box.visible = mode != 0
	ui_btn_deal.visible = mode == 1 and not playing
	ui_btn_hit.visible = mode == 1 and playing
	ui_btn_stand.visible = mode == 1 and playing
	ui_btn_double.visible = mode == 1 and playing
	ui_btn_double.disabled = not blackjack_can_double()
	ui_btn_red.visible = mode == 2
	ui_btn_black.visible = mode == 2
	if mode == 1 and not bj_player.is_empty():
		ui_dealer_label.text = "DEALER  %s" % (hand_text(bj_dealer, true) if playing else "%s  (%d)" % [hand_text(bj_dealer), hand_value(bj_dealer)])
		ui_player_label.text = "YOU  %s  (%d)   BET %d" % [hand_text(bj_player), hand_value(bj_player), bj_wager]
	else:
		ui_dealer_label.text = "" if mode != 2 else "ROULETTE  x%.1f  //  WIN CHANCE %d%%" % [roulette_payout_multiplier, int(round(red_black_win_chance * 100.0))]
		ui_player_label.text = ""
	if exit_locked:
		ui_btn_exit.text = "CASH OUT & EXIT"
	else:
		ui_btn_exit.text = "CLOSE & EXIT"
	_update_counter()

func _input(event: InputEvent) -> void:
	if ui_open and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		close_table()
		get_viewport().set_input_as_handled()

func _gp_env_and_sun() -> Array:
	var we: WorldEnvironment = null
	var key: DirectionalLight3D = null
	for ch in get_children():
		if ch is WorldEnvironment:
			we = ch
		elif ch is DirectionalLight3D:
			key = ch
	return [we.environment if we != null else null, key]

# ---------------------------------------------------------------- graphics pass (visual only)

## Rail-parlor look: warm crimson/amber grade, a thin warm haze with moonlight shafts through the skylights, PBR upgrade of the
## wood / brass / leather / carpet, drifting smoke and gold dust, scattered dropped chips and cards on the carpet, and PBR + rim +
## SSS on the dealer, croupier and gamblers. Visual only: no tables, wagers, exit or despair-scene logic is touched.
func _graphics_pass() -> void:
	var c := GKit.cfg(self)
	if not GKit.enabled(c) or not is_inside_tree():
		return
	var es := _gp_env_and_sun()
	var env: Environment = es[0]
	var sun_l: DirectionalLight3D = es[1]
	if env != null and int(c["graphics_quality_tier"]) >= 2 and GKit.SDK.forward_plus():
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.010
		env.volumetric_fog_albedo = Color(1.0, 0.82, 0.74)
		env.volumetric_fog_length = 40.0
		env.volumetric_fog_anisotropy = 0.5
	GKit.apply_world(self, c, env, sun_l, {
		"brightness": 1.03, "contrast": 1.1, "saturation": 1.1, "shadow": Color(1.0, 0.86, 0.92), "high": Color(1.08, 1.0, 0.88),
		"god_ray": 2.5, "glow_cap": 8.0, "fog_mul": 1.0, "fog_emission": Color(0.35, 0.12, 0.2), "fog_emission_energy": 0.25})
	GKit.dress_meshes(self, c, hall, PackedStringArray(["Tables", "Crowd", "Player"]), 70)
	GKit.cap_shadowed_lights(c, self)
	if player != null:
		GKit.ambient_particles(player, c, {"name": "GPSmoke", "amount": 90, "extents": Vector3(7, 2.4, 9), "size": 0.9, "lifetime": 12.0,
			"color": Color(0.8, 0.6, 0.62, 0.05), "velocity": Vector3(0.03, 0.02, 0.0), "turbulence": 0.4, "additive": false})
		GKit.ambient_particles(player, c, {"name": "GPGoldDust", "amount": 70, "extents": Vector3(8, 2.6, 9), "size": 0.045, "lifetime": 9.0,
			"color": Color(1.0, 0.82, 0.4, 0.5), "velocity": Vector3(0.0, 0.015, 0.0), "turbulence": 0.6})
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_inside_tree() or hall == null:
		return
	var seed_ := int(c["procedural_seed"])
	var chip := CylinderMesh.new()
	chip.top_radius = 0.06
	chip.bottom_radius = 0.06
	chip.height = 0.02
	chip.radial_segments = 10
	chip.rings = 1
	var chip_mat := StandardMaterial3D.new()
	chip_mat.albedo_color = Color(0.8, 0.1, 0.12)
	chip_mat.metallic = 0.1
	chip_mat.roughness = 0.35
	var card := QuadMesh.new()
	card.size = Vector2(0.06, 0.09)
	card.orientation = PlaneMesh.FACE_Y
	var card_mat := StandardMaterial3D.new()
	card_mat.albedo_color = Color(0.9, 0.88, 0.82)
	card_mat.roughness = 0.5
	card_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var area := Rect2(-6.2, -9.8, 12.4, 19.6)
	var keep_clear := func(lp: Vector3) -> bool:
		return absf(lp.x) > 0.5 or lp.z > 4.0 or lp.z < -9.0
	GKit.scatter(hall, c, chip, chip_mat, area, 70, seed_ + 21, 4.0, 8.0, Vector2(0.8, 1.2), keep_clear, false, 0.0)
	GKit.scatter(hall, c, card, card_mat, area, 110, seed_ + 22, 4.0, 8.0, Vector2(0.8, 1.3), keep_clear, false, 0.0)
	# people: dealer (robot) cyber, everyone else skin / cloth with a magenta-gold rim
	if crowd != null:
		for n in crowd.everyone:
			if is_instance_valid(n):
				var robot: bool = n == crowd.dealer
				GKit.apply_enemy_look(n, c, "enemy_cyber" if robot else "npc_skin", Color(1.0, 0.45, 0.8) if robot else Color(1.0, 0.75, 0.5))
