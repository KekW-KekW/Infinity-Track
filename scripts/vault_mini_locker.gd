extends Node3D
## One interactive mini locker in the Vault / Treasure Car (treasure_car_1.gd places mini_locker_count of them on the
## lower walls). Walk within interact_range and press E: the latch clacks, the door swings open, the status lamp turns
## green and the locker pays a random min_credits..max_credits (inclusive) Data Chips straight into the DATA CHIPS balance.
## It stays open (no farming) until the car is entered again.
## Local frame: origin = centre of the locker's back, on the wall face; +Z points out of the wall into the hall.

signal opened_locker(locker: Node3D, amount: int)

const DataChips := preload("res://scripts/data_chips.gd")
const VaultMaterials := preload("res://scripts/vault_car_materials.gd")
const W := 0.72
const H := 0.92
const D := 0.5
const RECESS := Vector2(1.08, 1.26)

var locker_number: int = 1
var min_credits: int = 3
var max_credits: int = 8
var interact_range: float = 1.7
## Chance (0-1) that opening the locker also drops a health potion (HP Stim-Pack). Set by treasure_car_1.gd.
var potion_chance: float = 0.3
var mats: VaultMaterials
var font: Font
var is_open: bool = false
## Chips the last open paid (for the car's readout / tests).
var last_payout: int = 0

var _door_pivot: Node3D
var _lamp_mat: ShaderMaterial
var _prompt: Label3D
var _prompt_panel: MeshInstance3D
var _inner_light: OmniLight3D
var _chips: Node3D
var _near: bool = false
var _t: float = 0.0
static var _latch_stream: AudioStreamWAV

func _ready() -> void:
	if mats == null:
		mats = VaultMaterials.new()
	_t = randf() * 3.0
	_build()

func _box(parent: Node, pos: Vector3, size: Vector3, mat: Material, shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _cyl(parent: Node, pos: Vector3, r: float, h: float, mat: Material, basis: Basis = Basis(), seg: int = 12) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = seg
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	mi.transform = Transform3D(basis, pos)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _build() -> void:
	var m := mats
	var face_z := Basis(Vector3.RIGHT, PI * 0.5)
	# recess cut into the deposit-box wall, with a brass frame
	_box(self, Vector3(0, 0, 0.012), Vector3(RECESS.x, RECESS.y, 0.02), m.recess, false)
	for e in [-1.0, 1.0]:
		var s: float = e
		_box(self, Vector3(s * (RECESS.x * 0.5 + 0.02), 0, 0.04), Vector3(0.05, RECESS.y + 0.09, 0.07), m.brass_plain)
		_box(self, Vector3(0, s * (RECESS.y * 0.5 + 0.02), 0.04), Vector3(RECESS.x + 0.09, 0.05, 0.07), m.brass_plain)
	# cabinet shell
	_box(self, Vector3(0, 0, 0.035), Vector3(W, H, 0.04), m.locker_body)
	for e in [-1.0, 1.0]:
		var s: float = e
		_box(self, Vector3(s * (W * 0.5 - 0.02), 0, D * 0.5), Vector3(0.04, H, D), m.locker_body)
		_box(self, Vector3(0, s * (H * 0.5 - 0.02), D * 0.5), Vector3(W, 0.04, D), m.locker_body)
		# front frame lip
		_box(self, Vector3(s * (W * 0.5 - 0.015), 0, D - 0.01), Vector3(0.035, H + 0.01, 0.03), m.brass_plain, false)
		_box(self, Vector3(0, s * (H * 0.5 - 0.015), D - 0.01), Vector3(W + 0.01, 0.035, 0.03), m.brass_plain, false)
	# mounting shelf + brackets under it
	_box(self, Vector3(0, -H * 0.5 - 0.035, D * 0.5 + 0.02), Vector3(W + 0.12, 0.05, D + 0.06), m.gunmetal)
	for e in [-1.0, 1.0]:
		var s: float = e
		var br := _box(self, Vector3(s * (W * 0.5 - 0.06), -H * 0.5 - 0.17, 0.17), Vector3(0.04, 0.05, 0.4), m.gunmetal)
		br.rotation.x = -0.6
	# interior: dark back, shelf, a stack of glowing data chips, a light that wakes up on open
	_box(self, Vector3(0, 0, 0.06), Vector3(W - 0.09, H - 0.09, 0.01), m.recess, false)
	_box(self, Vector3(0, -0.12, D * 0.5), Vector3(W - 0.09, 0.025, D - 0.08), m.gunmetal, false)
	_chips = Node3D.new()
	_chips.position = Vector3(0, -0.105, D * 0.5)
	add_child(_chips)
	var chip_cols := [VaultMaterials.CYAN, Color(1.0, 0.3, 0.9), VaultMaterials.CYAN, VaultMaterials.GOLD]
	for k in 4:
		var chip := _box(_chips, Vector3(-0.12 + float(k) * 0.08, 0.012 + float(k % 2) * 0.02, 0.02 - float(k % 3) * 0.04), Vector3(0.07, 0.016, 0.1), m.glow(chip_cols[k], 1.8, 0.0, 0.0), false)
		chip.rotation.y = float(k) * 0.4 - 0.5
	_inner_light = OmniLight3D.new()
	_inner_light.light_color = Color(0.4, 0.9, 1.0)
	_inner_light.light_energy = 0.0
	_inner_light.omni_range = 1.5
	_inner_light.position = Vector3(0, 0.15, D * 0.55)
	add_child(_inner_light)
	# status lamp over the door
	_lamp_mat = m.glow(Color(1.0, 0.12, 0.08), 2.6, 0.0, 0.0)
	_box(self, Vector3(W * 0.5 - 0.1, H * 0.5 + 0.045, D - 0.06), Vector3(0.12, 0.05, 0.06), m.gunmetal, false)
	_box(self, Vector3(W * 0.5 - 0.1, H * 0.5 + 0.045, D - 0.025), Vector3(0.08, 0.025, 0.012), _lamp_mat, false)
	# door on a hinge at the left front edge
	_door_pivot = Node3D.new()
	_door_pivot.position = Vector3(-W * 0.5 + 0.03, 0, D + 0.005)
	add_child(_door_pivot)
	var dw := W - 0.06
	var dh := H - 0.06
	var dc := Vector3(dw * 0.5, 0, 0)
	_box(_door_pivot, dc, Vector3(dw, dh, 0.045), m.locker_door)
	for e in [-1.0, 1.0]:
		var s: float = e
		_box(_door_pivot, dc + Vector3(s * (dw * 0.5 - 0.025), 0, 0.026), Vector3(0.03, dh - 0.02, 0.012), m.locker_brass, false)
		_box(_door_pivot, dc + Vector3(0, s * (dh * 0.5 - 0.025), 0.026), Vector3(dw - 0.02, 0.03, 0.012), m.locker_brass, false)
	for v in 3:
		_box(_door_pivot, dc + Vector3(-0.08, dh * 0.5 - 0.11 - float(v) * 0.045, 0.024), Vector3(0.36, 0.018, 0.01), m.bar_black, false)
	# keypad with a little cyan readout
	_box(_door_pivot, dc + Vector3(-0.17, -0.08, 0.03), Vector3(0.12, 0.17, 0.02), m.gunmetal, false)
	_box(_door_pivot, dc + Vector3(-0.17, -0.03, 0.041), Vector3(0.09, 0.04, 0.004), m.glow_cyan, false)
	for k in 6:
		_box(_door_pivot, dc + Vector3(-0.195 + float(k % 2) * 0.05, -0.085 - float(k / 2) * 0.03, 0.042), Vector3(0.03, 0.018, 0.006), m.brass_plain, false)
	# spoked wheel handle
	var wc := dc + Vector3(0.13, -0.07, 0.045)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.075
	tm.outer_radius = 0.1
	tm.rings = 24
	tm.ring_segments = 8
	ring.mesh = tm
	ring.material_override = m.locker_brass
	ring.transform = Transform3D(face_z, wc)
	_door_pivot.add_child(ring)
	for k in 3:
		_cyl(_door_pivot, wc, 0.009, 0.18, m.locker_brass, Basis(Vector3.FORWARD, float(k) * PI / 3.0), 6)
	_cyl(_door_pivot, wc + Vector3(0, 0, 0.012), 0.028, 0.03, m.locker_brass, face_z, 10)
	# number plate
	var plate := Label3D.new()
	plate.text = "%02d" % locker_number
	plate.font_size = 28
	plate.pixel_size = 0.0028
	plate.outline_size = 4
	plate.modulate = Color(0.08, 0.06, 0.02)
	plate.outline_modulate = Color(0.95, 0.75, 0.35)
	plate.position = dc + Vector3(0.13, dh * 0.5 - 0.1, 0.035)
	if font != null:
		plate.font = font
	_box(_door_pivot, dc + Vector3(0.13, dh * 0.5 - 0.1, 0.028), Vector3(0.14, 0.07, 0.008), m.locker_brass, false)
	_door_pivot.add_child(plate)
	# collision
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(W + 0.1, H + 0.1, D + 0.04)
	cs.shape = sh
	cs.position = Vector3(0, -0.02, D * 0.5)
	sb.add_child(cs)
	add_child(sb)
	# proximity prompt (project font) on a holo panel
	_prompt_panel = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.3, 0.24)
	_prompt_panel.mesh = q
	_prompt_panel.material_override = m.holo(q.size)
	_prompt_panel.position = Vector3(0, H * 0.5 + 0.38, D + 0.25)
	_prompt_panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_prompt_panel.visible = false
	add_child(_prompt_panel)
	_prompt = Label3D.new()
	_prompt.text = "[E] OPEN LOCKER"
	_prompt.font_size = 30
	_prompt.pixel_size = 0.0042
	_prompt.outline_size = 6
	_prompt.modulate = Color(0.75, 1.0, 1.0)
	_prompt.outline_modulate = Color(0.0, 0.12, 0.16)
	_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt.no_depth_test = true
	_prompt.render_priority = 2
	_prompt.position = _prompt_panel.position
	_prompt.visible = false
	if font != null:
		_prompt.font = font
	add_child(_prompt)

## Horizontal distance from the player to the locker's door.
func distance_to(p: Vector3) -> float:
	var front := global_transform * Vector3(0, 0, D)
	return Vector2(p.x - front.x, p.z - front.z).length()

func in_range(p: Vector3) -> bool:
	return not is_open and distance_to(p) <= interact_range

func set_near(v: bool) -> void:
	if v == _near:
		return
	_near = v and not is_open
	_prompt.visible = _near
	_prompt_panel.visible = _near

func _process(delta: float) -> void:
	_t += delta
	if _near:
		_prompt.modulate.a = 0.8 + 0.2 * sin(_t * 6.0)
	if not is_open and _lamp_mat != null:
		# slow red blink while locked, faster when the player is close
		var rate := 9.0 if _near else 2.4
		_lamp_mat.set_shader_parameter("power", 0.55 + 0.45 * (0.5 + 0.5 * sin(_t * rate)))

## Opens the locker and pays out. Returns the chips paid (0 if it was already open).
func open() -> int:
	if is_open:
		return 0
	is_open = true
	set_near(false)
	var lo := maxi(mini(min_credits, max_credits), 1)
	var hi := maxi(maxi(min_credits, max_credits), lo)
	var amount := randi_range(lo, hi)
	last_payout = amount
	DataChips.add(amount)
	_play_latch()
	_lamp_mat.set_shader_parameter("color", Color(0.25, 1.0, 0.35))
	_lamp_mat.set_shader_parameter("power", 1.0)
	var tw := create_tween()
	tw.tween_property(_door_pivot, "position:z", _door_pivot.position.z + 0.015, 0.06)
	tw.tween_property(_door_pivot, "rotation:y", deg_to_rad(-112.0), 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var lt := create_tween()
	lt.tween_interval(0.1)
	lt.tween_property(_inner_light, "light_energy", 0.9, 0.3)
	_float_readout(amount)
	_maybe_drop_potion()
	opened_locker.emit(self, amount)
	return amount

func _maybe_drop_potion() -> void:
	if randf() >= potion_chance:
		return
	var potion := Node3D.new()
	potion.set_script(load("res://scripts/potion_pickup.gd"))
	potion.set("magnet_radius", DataChips.chip_magnet_radius)
	get_parent().add_child(potion)
	var out := global_transform.basis.z.normalized()
	potion.global_position = global_transform * Vector3(0, -H * 0.5 + 0.1, D + 0.5)
	potion.set("burst_velocity", out * randf_range(0.8, 1.4) + Vector3(0, randf_range(2.6, 3.2), 0))

func _float_readout(amount: int) -> void:
	var l := Label3D.new()
	l.text = "+%d DATA CHIPS" % amount
	l.font_size = 44
	l.pixel_size = 0.0045
	l.outline_size = 8
	l.modulate = Color(0.55, 1.0, 1.0)
	l.outline_modulate = Color(0.0, 0.1, 0.14)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.render_priority = 3
	if font != null:
		l.font = font
	l.position = Vector3(0, 0.1, D + 0.35)
	add_child(l)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", 0.85, 1.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.6).set_delay(0.75)
	tw.chain().tween_callback(l.queue_free)

func _play_latch() -> void:
	if not is_inside_tree():
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = _make_latch()
	p.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") != -1 else &"Master"
	p.unit_size = 8.0
	p.volume_db = -2.0
	p.pitch_scale = randf_range(0.94, 1.06)
	p.position = Vector3(0, 0, D)
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()

## Procedural latch: two sharp bolt clicks, a low thunk as the bolt clears, then a short metallic hinge ring.
static func _make_latch() -> AudioStreamWAV:
	if _latch_stream != null:
		return _latch_stream
	var rate := 22050
	var n := int(rate * 0.6)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var lp := 0.0
	for i in n:
		var t := float(i) / rate
		var nz := rng.randf_range(-1.0, 1.0)
		lp += (nz - lp) * 0.35
		var hp := nz - lp
		var s := 0.0
		for ct in [0.0, 0.048]:
			var dt: float = t - float(ct)
			if dt >= 0.0 and dt < 0.04:
				s += hp * exp(-dt * 240.0) * 0.95
				s += sin(TAU * 2350.0 * dt) * exp(-dt * 170.0) * 0.32
		var d2 := t - 0.055
		if d2 >= 0.0:
			s += sin(TAU * 135.0 * d2) * exp(-d2 * 28.0) * 0.5
		var d3 := t - 0.1
		if d3 >= 0.0:
			var env := exp(-d3 * 6.5) * minf(d3 / 0.025, 1.0)
			s += (sin(TAU * 820.0 * d3 + sin(TAU * 5.0 * d3) * 2.5) * 0.11 + sin(TAU * 1313.0 * d3) * 0.06 + sin(TAU * 2071.0 * d3) * 0.035) * env
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 26000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	_latch_stream = w
	return w
