extends Node3D
## The Casino Car's people (casino_car_1): a robot blackjack dealer, a human croupier and casino_npc_count patrons at the tables,
## in the booths, at the cocktail tables and standing. NPC blackjack hands are dealt and played out card by card, NPC roulette
## bets go down on the layout and the wheel spins for them; each player reacts to the result. All of it is decoration: none of
## it touches the player's Data Chips, combat, the HUD or the EXIT.
## The despair scene: despair_gambler_trigger_time seconds into the car, the suited gambler at the roulette table (Joe) goes
## all in and loses, stands, turns away from the table and shoots himself. One gunshot, a muzzle flash, a brief flicker of the
## lights and a collapse, with no blood; the room reacts and goes quiet (roulette closes, blackjack pauses, no more cheering).
## It waits while the player has a table open, and is skipped when casino_npc_count is 0.

const NPC := preload("res://scripts/casino_npc.gd")
const Tables := preload("res://scripts/casino_tables.gd")
const Parlor := preload("res://scripts/casino_parlor.gd")
const Prints := preload("res://scripts/casino_prints.gd")
const Kit := preload("res://scripts/pirate_kit.gd")
const M := preload("res://scripts/casino_materials.gd")
const GUNSHOT := "res://sounds/gun shot squid game.mp3"
const FONT_PATH := "res://fonts/frosty_ui.tres"
## The despair gambler's spoken line: typed out letter by letter, floating this far above his head (1 ft = 0.3048 m).
@export var despair_line_text: String = "this can't be"
@export var despair_line_height: float = 0.3048
@export var despair_line_char_time: float = 0.09
@export var despair_line_pixel_size: float = 0.004
@export var despair_line_font_size: int = 64

## Patron slots in fill order: [character, place, index, height, tint]. Joe (the despair gambler) is always first.
## place: "rl" = roulette seat, "bj" = blackjack stool, "booth" / "lounge" = parlor seats, "stand" = STANDS entry.
const SLOTS := [
	["joe", "rl", 1, 1.8, Color(1, 1, 1)],
	["louise", "bj", 1, 1.7, Color(1, 1, 1)],
	["josh", "bj", 5, 1.8, Color(1, 1, 1)],
	["kate", "rl", 3, 1.68, Color(1, 1, 1)],
	["martha", "booth", 1, 1.66, Color(1, 1, 1)],
	["josh", "booth", 10, 1.78, Color(0.72, 0.82, 1.05)],
	["kate", "lounge", 1, 1.7, Color(1.1, 0.86, 0.8)],
	["louise", "stand", 0, 1.7, Color(0.85, 0.95, 1.1)],
	["martha", "rl", 5, 1.66, Color(1.0, 0.82, 0.86)],
	["joe", "booth", 6, 1.78, Color(0.75, 0.75, 0.85)],
	["kate", "bj", 3, 1.68, Color(0.8, 0.95, 0.85)],
	["josh", "lounge", 2, 1.8, Color(1.05, 0.95, 0.75)],
]
## Standing spots in hall metres: [position, yaw].
const STANDS := [[Vector3(4.7, 0, -4.9), -PI * 0.5], [Vector3(-1.5, 0, 9.4), PI * 0.8]]

var tables: Tables
var parlor: Parlor
var hall: Node3D
var trigger_time := 120.0
## Seconds in when every gambler stands, says the line and collapses (0 = off).
var collapse_time := 60.0
var collapse_started := false
var npc_count := 8
## Returns true while the player has a table open (the despair scene waits for it, up to 20 s).
var player_busy := Callable()

var dealer: NPC
var croupier: NPC
var joe: NPC
var joe_rec: Dictionary = {}
var bj_players: Array[Dictionary] = []
var rl_players: Array[Dictionary] = []
var loungers: Array[NPC] = []
var standers: Array[NPC] = []
var everyone: Array[NPC] = []
var elapsed := 0.0
var despair_started := false
var despair_done := false
var rl_closed := false
var subdued := false
var bj_pause_until := 0.0
var shot_fired := false
var _rl_busy := false
var _hold := 0.0
var _rng := RandomNumberGenerator.new()
var _gun: Node3D
var _gun_hand := "RightHand"
var _raise_time := 4.3
## The draw starts this far into the "raise" clip (its first seconds are a slow lift).
var _raise_from := 0.0
var _gun_follow := false
var _line: Label3D
var _accessories: Array = [] # [node, npc, bone, world offset fn]

func start(t: Tables, p: Parlor, hall_node: Node3D, count: int, trigger: float, collapse: float = 60.0) -> void:
	collapse_time = collapse
	tables = t
	parlor = p
	hall = hall_node
	npc_count = clampi(count, 0, SLOTS.size())
	trigger_time = trigger
	_rng.randomize()
	_spawn_staff()
	_spawn_patrons()
	_bj_loop()
	_rl_loop()
	_ambient_loop()
	_setup_late()

func _process(delta: float) -> void:
	elapsed += delta
	if collapse_time > 0.0 and not collapse_started and not despair_started and elapsed >= collapse_time:
		_collapse()
	if _gun_follow and is_instance_valid(_gun) and joe != null:
		_aim_gun()
	if _line != null and is_instance_valid(joe):
		_line.global_position = joe.bone_global("Head").origin + Vector3.UP * despair_line_height

## A one-shot Timer child: freed with the crowd, so a wait never resumes after the car is gone.
func _wait(sec: float) -> void:
	var t := Timer.new()
	t.one_shot = true
	t.wait_time = maxf(sec, 0.01)
	add_child(t)
	t.start()
	await t.timeout
	t.queue_free()

# ================================================================ spawning

func _spawn(who: String, parent: Node3D, pos: Vector3, yaw: float, height: float, seated: bool, clip: StringName, tint: Color = Color(1, 1, 1)) -> NPC:
	var n := NPC.new()
	n.name = "Npc_" + who
	n.position = pos
	n.rotation.y = yaw
	parent.add_child(n)
	if not n.setup(who, height, seated, clip, tint):
		n.queue_free()
		return null
	everyone.append(n)
	return n

func _spawn_staff() -> void:
	dealer = _spawn("ybot", tables.bj_root, Vector3(0, 0, -0.55), 0.0, 1.8, false, &"idle")
	if dealer != null:
		for i in dealer.mats.size():
			var m := dealer.mats[i]
			m.albedo_texture = null
			var joints := String(m.resource_name).to_lower().contains("joint")
			m.albedo_color = Color(0.09, 0.08, 0.085) if joints else Color(0.95, 0.68, 0.32)
			m.metallic = 0.6 if joints else 1.0
			m.roughness = 0.45 if joints else 0.28
	croupier = _spawn("leonard", tables.rl_root, Vector3(-1.62, 0, -2.05), PI * 0.5, 1.82, false, &"idle")

func _spawn_patrons() -> void:
	var booth: Array = []
	var lounge: Array = []
	for s: Dictionary in parlor.seats:
		(booth if s["kind"] == "booth" else lounge).append(s)
	var rl_seats := tables.rl_seats()
	for i in npc_count:
		var row: Array = SLOTS[i]
		var who: String = row[0]
		var place: String = row[1]
		var idx: int = row[2]
		var hgt: float = row[3]
		var tint: Color = row[4]
		match place:
			"rl":
				var s: Dictionary = rl_seats[idx]
				var n := _spawn(who, tables.rl_root, s["pos"], s["yaw"], hgt, true, &"tap" if i == 0 else &"sit", tint)
				if n == null:
					continue
				var bank := tables.stack(tables.rl_root, tables.rl_bank_pos(s), 30 if i == 0 else _rng.randi_range(12, 28), _rng.randi())
				var rec := {"npc": n, "seat": s, "bank": bank, "bet": null, "pick": {}}
				rl_players.append(rec)
				if i == 0:
					joe = n
					joe_rec = rec
			"bj":
				var s2 := tables.bj_seat(idx)
				var n2 := _spawn(who, tables.bj_root, s2["pos"], s2["yaw"], hgt, true, &"sit", tint)
				if n2 == null:
					continue
				var bank2 := tables.stack(tables.bj_root, tables.bj_bank_pos(idx), _rng.randi_range(12, 30), _rng.randi())
				bj_players.append({"npc": n2, "seat": idx, "bank": bank2, "bet": null, "hand": [], "cards": []})
			"booth", "lounge":
				var list: Array = booth if place == "booth" else lounge
				if idx >= list.size():
					continue
				var s3: Dictionary = list[idx]
				var n3 := _spawn(who, hall, s3["pos"], s3["yaw"], hgt, true, [&"talk", &"sit"][i % 2], tint)
				if n3 != null:
					loungers.append(n3)
			"stand":
				var st: Array = STANDS[idx % STANDS.size()]
				var n4 := _spawn(who, hall, st[0], st[1], hgt, false, &"drunk", tint)
				if n4 != null:
					standers.append(n4)
	bj_players.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["seat"]) > int(b["seat"]))

## After the first poses: the dealer's visor and bow tie, Joe's gun hand and draw timing.
func _setup_late() -> void:
	await _wait(0.3)
	if dealer != null:
		_dress_dealer()
	if joe != null:
		var r := joe.sample_reach(&"raise", "Head", 0.34)
		if not r.is_empty():
			_gun_hand = r["hand"]
			_raise_time = clampf(float(r["time"]) + 0.3, 1.0, 6.0)

func _dress_dealer() -> void:
	var head := dealer.attach("Head")
	var neck := dealer.attach("Neck")
	if head == null or neck == null:
		return
	await get_tree().process_frame
	var fwd := dealer.global_basis.z.normalized()
	var up := Vector3.UP
	var hg := dealer.bone_global("Head").origin
	var k := Kit.new()
	k.box(M.NEON_CYAN, Vector3.ZERO, Vector3(0.17, 0.035, 0.02), Basis.IDENTITY, 0, 0.008)
	var visor := Node3D.new()
	k.commit(visor, false, "Visor")
	head.add_child(visor)
	visor.global_transform = Transform3D(dealer.global_basis.orthonormalized(), hg + up * 0.08 + fwd * 0.1)
	var k2 := Kit.new()
	for e: float in [-1.0, 1.0]:
		k2.box(M.BLACK, Vector3(e * 0.032, 0, 0), Vector3(0.05, 0.04, 0.015), Basis(Vector3.FORWARD, e * 0.3), 0, 0.006)
	k2.box(M.BLACK, Vector3.ZERO, Vector3(0.018, 0.022, 0.02), Basis.IDENTITY, 0, 0.004)
	var tie := Node3D.new()
	k2.commit(tie, false, "BowTie")
	neck.add_child(tie)
	var ng := dealer.bone_global("Neck").origin
	tie.global_transform = Transform3D(dealer.global_basis.orthonormalized(), ng + fwd * 0.075 - up * 0.02)
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.3, 0.9, 1.0)
	glow.light_energy = 0.25
	glow.omni_range = 0.9
	visor.add_child(glow)

# ================================================================ blackjack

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

func _bj_loop() -> void:
	await _wait(2.5)
	while true:
		await _wait(_rng.randf_range(3.0, 5.5))
		while elapsed < bj_pause_until or bj_players.is_empty() or dealer == null:
			await _wait(1.0)
		await _bj_round()

func _bj_round() -> void:
	var deck: Array = range(52)
	deck.shuffle()
	var all_cards: Array = []
	# bets
	for p in bj_players:
		var n := _rng.randi_range(2, 7)
		var bank: MultiMeshInstance3D = p["bank"]
		if Tables.stack_count(bank) < n + 2:
			Tables.set_stack(bank, _rng.randi_range(20, 30)) # buys back in
		Tables.set_stack(bank, Tables.stack_count(bank) - n)
		var bet := tables.stack(tables.bj_root, bank.position, n, _rng.randi())
		tables.slide(bet, tables.bj_bet_pos(int(p["seat"])), 0.5)
		p["bet"] = bet
		p["bet_n"] = n
		p["hand"] = []
		p["cards"] = []
		(p["npc"] as NPC).react(&"tap", 2.5)
		await _wait(0.25)
	await _wait(0.8)
	dealer.set_base(&"deal")
	var dealer_hand: Array = []
	var dcards: Array = []
	for r in 2:
		for p in bj_players:
			var c: int = deck.pop_back()
			(p["hand"] as Array).append(c)
			var card := tables.deal_card(c, tables.bj_card_pos(int(p["seat"]), (p["hand"] as Array).size() - 1), tables.bj_seat_angle(int(p["seat"])), true)
			(p["cards"] as Array).append(card)
			all_cards.append(card)
			await _wait(0.42)
		var dc: int = deck.pop_back()
		dealer_hand.append(dc)
		var dcard := tables.deal_card(dc, tables.bj_dealer_card_pos(r), 0.0, r == 0)
		dcards.append(dcard)
		all_cards.append(dcard)
		await _wait(0.42)
	dealer.set_base(&"idle")
	# each player draws (a cautious basic strategy)
	for p in bj_players:
		await _wait(0.9)
		var hand: Array = p["hand"]
		while hand_value(hand) < 17 and (hand_value(hand) < 12 or _rng.randf() < 0.5) and hand.size() < 5:
			(p["npc"] as NPC).react(&"talk", 1.4)
			dealer.play(&"deal")
			await _wait(0.35)
			var c2: int = deck.pop_back()
			hand.append(c2)
			var card2 := tables.deal_card(c2, tables.bj_card_pos(int(p["seat"]), hand.size() - 1), tables.bj_seat_angle(int(p["seat"])), true)
			(p["cards"] as Array).append(card2)
			all_cards.append(card2)
			await _wait(0.8)
		dealer.play(&"idle")
		if hand_value(hand) > 21:
			(p["npc"] as NPC).react(&"lose" if subdued else [&"angry", &"lose"][_rng.randi() % 2])
	# dealer reveals and draws to 17
	await _wait(0.6)
	tables.flip_card(dcards[1])
	await _wait(0.9)
	while hand_value(dealer_hand) < 17 and dealer_hand.size() < 6:
		dealer.play(&"deal")
		var c3: int = deck.pop_back()
		dealer_hand.append(c3)
		var card3 := tables.deal_card(c3, tables.bj_dealer_card_pos(dealer_hand.size() - 1), 0.0, true)
		all_cards.append(card3)
		await _wait(0.8)
	dealer.set_base(&"idle")
	# settle
	var dv := hand_value(dealer_hand)
	for p in bj_players:
		var pv := hand_value(p["hand"])
		var bet: MultiMeshInstance3D = p["bet"]
		var bank: MultiMeshInstance3D = p["bank"]
		var n: int = p["bet_n"]
		var npc: NPC = p["npc"]
		if pv <= 21 and (dv > 21 or pv > dv):
			Tables.set_stack(bet, n * 2)
			_collect(bet, bank, n * 2, 0.6)
			if not subdued:
				npc.react([&"win", &"cheer", &"clap", &"laugh"][_rng.randi() % 4])
		elif pv <= 21 and pv == dv:
			_collect(bet, bank, n, 0.5)
			npc.react(&"talk", 2.0)
		else:
			_lose_to(bet, tables.bj_root, Vector3(0, Tables.TOP_Y, 0.1))
			if pv <= 21:
				npc.react(&"lose" if subdued else [&"lose", &"angry", &"talk"][_rng.randi() % 3])
		await _wait(0.3)
	await _wait(2.4)
	tables.sweep_cards(all_cards)

## Winnings join the bank stack.
func _collect(bet: MultiMeshInstance3D, bank: MultiMeshInstance3D, n: int, delay: float) -> void:
	await _wait(delay)
	if not is_instance_valid(bet):
		return
	var tw := tables.slide(bet, bank.position, 0.5)
	await tw.finished
	if is_instance_valid(bank):
		Tables.set_stack(bank, Tables.stack_count(bank) + n)
	if is_instance_valid(bet):
		bet.queue_free()

## Lost chips slide to the house and vanish.
func _lose_to(bet: MultiMeshInstance3D, _parent: Node3D, house: Vector3) -> void:
	if not is_instance_valid(bet):
		return
	var tw := tables.slide(bet, house, 0.6)
	await tw.finished
	if is_instance_valid(bet):
		bet.queue_free()

# ================================================================ roulette

func _rl_loop() -> void:
	await _wait(4.0)
	while not rl_closed:
		await _wait(_rng.randf_range(3.5, 6.0))
		if _despair_due():
			if player_busy.is_valid() and bool(player_busy.call()) and _hold < 20.0:
				_hold += 1.0
				await _wait(1.0)
				continue
			await _despair()
			continue
		if rl_players.is_empty() or croupier == null or tables.spinning:
			continue
		await _rl_round()

func _despair_due() -> bool:
	return not despair_started and joe != null and elapsed >= trigger_time

func _rl_round() -> void:
	_rl_busy = true
	for p in rl_players:
		var bank: MultiMeshInstance3D = p["bank"]
		var n := _rng.randi_range(2, 6)
		if Tables.stack_count(bank) < n + 1:
			if p["npc"] == joe:
				n = maxi(Tables.stack_count(bank) - 1, 1)
			else:
				Tables.set_stack(bank, _rng.randi_range(18, 28))
		Tables.set_stack(bank, Tables.stack_count(bank) - n)
		var pick := {}
		var to: Vector3
		if _rng.randf() < 0.35:
			pick["num"] = _rng.randi_range(0, 36)
			to = tables.rl_number_pos(pick["num"])
		else:
			pick["red"] = _rng.randf() < 0.5
			to = tables.rl_colour_pos(pick["red"])
		to += Vector3(_rng.randf_range(-0.035, 0.035), 0, _rng.randf_range(-0.035, 0.035))
		var bet := tables.stack(tables.rl_root, bank.position, n, _rng.randi())
		tables.slide(bet, to, 0.55)
		p["bet"] = bet
		p["bet_n"] = n
		p["pick"] = pick
		await _wait(0.35)
	croupier.react(&"deal", 2.6)
	await _wait(1.4)
	# Joe mostly loses: he is the one sliding toward the edge
	var num := tables.random_number()
	if joe_rec.has("pick") and _rng.randf() < 0.7:
		for tries in 20:
			if not _wins(joe_rec["pick"], num):
				break
			num = tables.random_number()
	tables.spin(num, 6.5)
	await tables.spin_finished
	await _wait(0.6)
	croupier.react(&"deal", 3.2)
	for p in rl_players:
		var bet: MultiMeshInstance3D = p["bet"]
		var npc: NPC = p["npc"]
		var n: int = p["bet_n"]
		if _wins(p["pick"], num):
			var pay := n * (36 if (p["pick"] as Dictionary).has("num") else 2)
			Tables.set_stack(bet, mini(pay, 40))
			_collect(bet, p["bank"], mini(pay, 40), 0.8)
			if not subdued:
				npc.react([&"win", &"cheer", &"clap"][_rng.randi() % 3])
		else:
			_lose_to(bet, tables.rl_root, Vector3(-0.85, Tables.TOP_Y + 0.04, -0.55))
			if npc == joe:
				npc.react([&"lose", &"angry"][_rng.randi() % 2])
				npc.base_clip = &"tap"
			elif _rng.randf() < 0.5:
				npc.react(&"lose" if _rng.randf() < 0.5 else &"talk")
		await _wait(0.25)
	await _wait(2.0)
	_rl_busy = false

static func _wins(pick: Dictionary, num: int) -> bool:
	if pick.has("num"):
		return int(pick["num"]) == num
	if pick.has("red"):
		return num != 0 and Prints.is_red(num) == bool(pick["red"])
	return false

## The player's Red or Black result also spins the wheel when it is free.
func player_spin(colour: String) -> void:
	if tables == null or tables.spinning or _rl_busy or rl_closed:
		return
	tables.spin(tables.random_number(colour), 4.5)

# ================================================================ booths / lounge / standing

func _ambient_loop() -> void:
	await _wait(3.0)
	while true:
		await _wait(_rng.randf_range(4.0, 8.0))
		var pool: Array[NPC] = []
		pool.append_array(loungers)
		pool.append_array(standers)
		if pool.is_empty():
			continue
		var n: NPC = pool[_rng.randi() % pool.size()]
		if n.locked or n.busy():
			continue
		if n.seated:
			if subdued:
				n.react(&"talk" if _rng.randf() < 0.5 else &"sit", 4.0)
			else:
				n.react([&"laugh", &"clap", &"talk", &"laugh", &"cheer"][_rng.randi() % 5])
		else:
			n.react(&"idle" if subdued else (&"laugh_stand" if _rng.randf() < 0.6 else &"idle"), 5.0)

# ================================================================ the collapse event

## Every gambler (not the dealer or croupier) stands, says the line, then falls and fades out. Stylized: no weapon, no blood.
func _collapse() -> void:
	collapse_started = true
	despair_started = true
	rl_closed = true
	_rl_busy = true
	bj_pause_until = INF
	if croupier != null:
		croupier.locked = true
		croupier.play(&"terrified", 0.3)
	_dim_room(0.7, 3.0)
	for n in everyone:
		if is_instance_valid(n) and n != dealer and n != croupier:
			_collapse_one(n, _rng.randf_range(0.0, 1.2))
	await _wait(16.0)
	if croupier != null:
		croupier.locked = false
		croupier.set_base(&"idle", 1.0)

func _collapse_one(n: NPC, delay: float) -> void:
	n.locked = true
	await _wait(delay)
	if not is_instance_valid(n):
		return
	if n.seated and n.has(&"stand_up"):
		n.play(&"stand_up", 0.25)
		await _wait(n.length(&"stand_up") - 0.04)
		if not is_instance_valid(n):
			return
		var he := n.hip_end(&"stand_up")
		var h0 := n.hip_start(&"defeated")
		n.position += n.transform.basis * Vector3(he.x - h0.x, 0, he.z - h0.z)
	n.play(&"defeated" if n.has(&"defeated") else &"idle", 0.2)
	var lab := Label3D.new()
	lab.text = "This can't be..."
	lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lab.font_size = 48
	lab.pixel_size = 0.004
	lab.outline_size = 14
	lab.modulate = Color(1.0, 0.92, 0.85)
	lab.position = Vector3(0, 1.45, 0)
	n.add_child(lab)
	await _wait(2.4)
	if not is_instance_valid(n):
		return
	lab.queue_free()
	if n.has(&"die"):
		n.play(&"die", 0.2)
		await _wait(n.length(&"die"))
	else:
		await _wait(1.0)
	if not is_instance_valid(n):
		return
	for m in n.mats:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		create_tween().tween_property(m, "albedo_color:a", 0.0, 1.5)
	await _wait(1.6)
	if is_instance_valid(n):
		n.visible = false

# ================================================================ the despair scene

func _despair() -> void:
	despair_started = true
	_rl_busy = true
	var rec := joe_rec
	joe.locked = true
	# the others sit this one out and watch
	for p in rl_players:
		if p["npc"] != joe:
			(p["npc"] as NPC).set_base(&"sit")
	# everything left goes on one number
	var bank: MultiMeshInstance3D = rec["bank"]
	if Tables.stack_count(bank) < 6:
		Tables.set_stack(bank, 9)
	var lucky := 17
	tables.slide(bank, tables.rl_number_pos(lucky), 0.9)
	joe.play(&"tap")
	_dim_room(0.72, 2.5)
	await _wait(1.6)
	croupier.react(&"deal", 2.6)
	await _wait(1.0)
	var num := tables.random_number()
	while num == lucky:
		num = tables.random_number()
	tables.spin(num, 7.5)
	await tables.spin_finished
	await _wait(0.5)
	joe.play(&"lose")
	croupier.react(&"deal", 3.0)
	_lose_to(bank, tables.rl_root, Vector3(-0.85, Tables.TOP_Y + 0.04, -0.55))
	await _wait(3.7)
	joe.play(&"angry")
	await _wait(3.1)
	# pushes the chair back and stands up
	var back := -joe.transform.basis.z.normalized()
	var tw := create_tween()
	tw.tween_property(joe, "position", joe.position + back * 0.36, 0.55).set_trans(Tween.TRANS_SINE)
	if tables.despair_chair != null:
		tw.parallel().tween_property(tables.despair_chair, "position", tables.despair_chair.position + back * 0.42, 0.55).set_trans(Tween.TRANS_SINE)
	joe.play(&"sit", 0.3)
	await _wait(0.55)
	joe.play(&"stand_up", 0.2)
	await _wait(joe.length(&"stand_up") - 0.04)
	var he := joe.hip_end(&"stand_up")
	var h0 := joe.hip_start(&"defeated")
	joe.position += joe.transform.basis * Vector3(he.x - h0.x, 0, he.z - h0.z)
	joe.play(&"defeated", 0.0)
	_say_despair_line()
	# turns away from the table, toward the aisle
	var tw2 := create_tween()
	tw2.tween_property(joe, "rotation:y", joe.rotation.y + PI, 2.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await _wait(3.6)
	_clear_despair_line()
	# the gun comes out
	_gun = _make_pistol()
	hall.add_child(_gun)
	_gun_follow = true
	_aim_gun()
	joe.play(&"raise", 0.35)
	_raise_from = clampf(_raise_time - 2.3, 0.0, 3.0)
	if _raise_from > 0.0:
		joe.anim.seek(_raise_from, true)
	if croupier != null:
		croupier.locked = true
		croupier.play(&"terrified")
	await _wait(_raise_time - _raise_from + 0.25)
	_fire()
	joe.play(&"die", 0.06)
	_react_to_shot()
	await _wait(0.55)
	_drop_gun()
	await _wait(joe.length(&"die"))
	despair_done = true
	rl_closed = true
	subdued = true
	bj_pause_until = elapsed + 45.0
	_dim_room(0.85, 6.0)
	await _wait(10.0)
	if croupier != null:
		croupier.locked = false
		croupier.set_base(&"idle", 1.0)

## Joe's line, typed out one letter at a time 1 ft above his head (only him, only in the despair scene).
func _say_despair_line() -> void:
	_line = Label3D.new()
	_line.top_level = true
	_line.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_line.no_depth_test = true
	_line.fixed_size = false
	_line.pixel_size = despair_line_pixel_size
	_line.font_size = despair_line_font_size
	_line.outline_size = 12
	_line.modulate = Color(0.9, 0.98, 1.0)
	_line.outline_modulate = Color(0.05, 0.1, 0.2)
	if ResourceLoader.exists(FONT_PATH):
		_line.font = load(FONT_PATH) as Font
	_line.text = despair_line_text
	_line.visible_characters = 0
	add_child(_line)
	_line.global_position = joe.bone_global("Head").origin + Vector3.UP * despair_line_height
	create_tween().tween_property(_line, "visible_characters", despair_line_text.length(), despair_line_char_time * despair_line_text.length())

func _clear_despair_line() -> void:
	if _line == null:
		return
	var l := _line
	_line = null
	var tw := create_tween()
	tw.tween_property(l, "modulate:a", 0.0, 0.3)
	tw.tween_callback(l.queue_free)

func _react_to_shot() -> void:
	var jp := joe.global_position
	for n in everyone:
		if n == joe or not is_instance_valid(n):
			continue
		var d := n.global_position.distance_to(jp)
		if n == croupier:
			continue
		if n.seated:
			if d < 7.0 * hall.scale.x and n.has(&"startle"):
				_lock_for(n, &"startle", n.length(&"startle"), &"sit")
			else:
				_lock_for(n, &"lose", n.length(&"lose"), &"sit")
		else:
			_lock_for(n, &"terrified", 9.0, &"idle")

func _lock_for(n: NPC, clip: StringName, sec: float, after: StringName) -> void:
	n.locked = true
	n.play(clip, 0.15)
	await _wait(sec - 0.2)
	if is_instance_valid(n):
		n.locked = false
		n.set_base(after, 0.6)

func _dim_room(k: float, dur: float) -> void:
	for l in parlor.lights_warm:
		if not l.has_meta("e0"):
			l.set_meta("e0", l.light_energy)
		create_tween().tween_property(l, "light_energy", float(l.get_meta("e0")) * k, dur)

func _make_pistol() -> Node3D:
	var g := Node3D.new()
	g.name = "Pistol"
	var k := Kit.new()
	# barrel along +z, grip down -y; the grip centre is the node origin
	k.box(M.GUNMETAL, Vector3(0, 0.055, 0.045), Vector3(0.026, 0.03, 0.165), Basis.IDENTITY, 2, 0.004)
	k.box(M.GUNMETAL, Vector3(0, 0.032, 0.035), Vector3(0.022, 0.02, 0.13), Basis.IDENTITY, 2, 0.003)
	k.box(M.RUBBER, Vector3(0, 0.0, -0.01), Vector3(0.025, 0.085, 0.036), Basis(Vector3.RIGHT, 0.22), 1, 0.005)
	k.ring(M.GUNMETAL, Vector3(0, 0.018, 0.028), Vector3.RIGHT, 0.016, 0.0028, 10, 4)
	k.commit(g, false, "Pistol")
	var mz := Node3D.new()
	mz.name = "Muzzle"
	mz.position = Vector3(0, 0.055, 0.13)
	g.add_child(mz)
	return g

## The gun follows Joe's hand; it points down and forward while drawn and turns toward his head as the hand comes up.
func _aim_gun() -> void:
	var hand := joe.bone_global(_gun_hand).origin
	var mid_name := _gun_hand + "Middle1"
	var fing := joe.bone_global(mid_name).origin
	var grip := hand.lerp(fing, 0.5)
	var head := joe.bone_global("Head").origin + Vector3.UP * 0.07
	var to_head := head - grip
	var dist := to_head.length()
	var w := smoothstep(0.5, 0.28, dist)
	var fwd := joe.global_basis.z.normalized()
	var low := (fwd * 0.6 + Vector3.DOWN).normalized()
	var dir := low.slerp(to_head / maxf(dist, 0.001), w).normalized()
	var x := Vector3.UP.cross(dir)
	if x.length_squared() < 0.0001:
		x = Vector3.RIGHT
	x = x.normalized()
	var y := dir.cross(x).normalized()
	var b := Basis(x, y, dir)
	var pos := grip
	# keep the muzzle at the temple instead of inside the head
	var muzzle_dist := (head - (pos + b * Vector3(0, 0.055, 0.13))).length()
	if w > 0.5 and muzzle_dist < 0.1:
		pos -= dir * (0.1 - muzzle_dist)
	_gun.global_transform = Transform3D(b, pos)

func _fire() -> void:
	shot_fired = true
	var mz := _gun.get_node("Muzzle") as Node3D
	var at := mz.global_position
	var snd := AudioStreamPlayer3D.new()
	snd.stream = load(GUNSHOT)
	snd.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") != -1 else &"Master"
	snd.unit_size = 10.0
	snd.max_distance = 80.0
	hall.add_child(snd)
	snd.global_position = at
	snd.play()
	snd.finished.connect(snd.queue_free)
	# flash
	var fl := OmniLight3D.new()
	fl.light_color = Color(1.0, 0.75, 0.4)
	fl.light_energy = 9.0
	fl.omni_range = 5.0
	hall.add_child(fl)
	fl.global_position = at
	var tw := create_tween()
	tw.tween_property(fl, "light_energy", 0.0, 0.12)
	tw.tween_callback(fl.queue_free)
	var flash := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.05
	sm.height = 0.1
	sm.radial_segments = 8
	sm.rings = 4
	flash.mesh = sm
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(3.0, 2.2, 1.0)
	flash.material_override = fm
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hall.add_child(flash)
	flash.global_position = at
	var tw2 := create_tween()
	tw2.tween_property(flash, "scale", Vector3.ONE * 0.1, 0.07)
	tw2.tween_callback(flash.queue_free)
	# a little grey smoke
	for i in 6:
		var puff := MeshInstance3D.new()
		var pm := SphereMesh.new()
		pm.radius = 0.05
		pm.height = 0.1
		pm.radial_segments = 8
		pm.rings = 4
		puff.mesh = pm
		var smat := StandardMaterial3D.new()
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smat.albedo_color = Color(0.7, 0.7, 0.7, 0.35)
		puff.material_override = smat
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hall.add_child(puff)
		puff.global_position = at
		var drift := Vector3(_rng.randf_range(-0.12, 0.12), _rng.randf_range(0.1, 0.3), _rng.randf_range(-0.12, 0.12))
		var tw3 := create_tween()
		tw3.tween_property(puff, "global_position", at + drift, 1.4).set_ease(Tween.EASE_OUT)
		tw3.parallel().tween_property(puff, "scale", Vector3.ONE * 2.6, 1.4)
		tw3.parallel().tween_property(smat, "albedo_color:a", 0.0, 1.4)
		tw3.tween_callback(puff.queue_free)
	# the lights stutter once
	for l in parlor.lights_warm:
		var e := l.light_energy
		var tw4 := create_tween()
		tw4.tween_property(l, "light_energy", e * 0.35, 0.04)
		tw4.tween_property(l, "light_energy", e, 0.18)

func _drop_gun() -> void:
	_gun_follow = false
	if not is_instance_valid(_gun):
		return
	var g := _gun.global_transform
	var land := g.origin + joe.global_basis.z * 0.25
	land.y = hall.global_position.y + 0.02 * hall.scale.x
	var flat := Basis(Vector3.UP, _rng.randf() * TAU) * Basis(Vector3.FORWARD, PI * 0.5)
	var tw := create_tween()
	tw.tween_property(_gun, "global_position", land, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(_gun, "global_basis", flat, 0.45)
