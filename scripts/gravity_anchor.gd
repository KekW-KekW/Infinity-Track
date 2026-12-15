extends Node3D
## Graviton Anchor (Gravity Car): a gimballed field generator on a hex plinth. While it is charged (violet core, spinning
## rings) one slash of the Laser Light Blade overloads it: it emits `triggered`, and gravity_car_1.gd answers with a gravity
## surge that drops every hovering Cyber Eye. During a surge and while it recharges it cannot be slashed (`alive` is false,
## which also keeps status effects and health bars off it). Built in code from gravity_deck_builder.gd / gravity_materials.gd.
## Everything is pushed in by the car before add_child.

signal triggered(anchor: Node3D)

const Kit := preload("res://scripts/gravity_deck_builder.gd")
const Mats := preload("res://scripts/gravity_materials.gd")

enum { READY, SURGING, RECHARGING }

## Blade-target contract: only slashable while charged.
var alive: bool = true
var mats: Dictionary = {}
var label_font: Font
var calm_color: Color = Color(0.6, 0.3, 1.6)
var surge_color: Color = Color(1.6, 0.6, 0.12)
## Height the surge beam reaches (the ceiling rail).
var beam_top: float = 13.0

var state: int = READY
var _t: float = 0.0
var _surge_dur: float = 6.0
var _recharge_dur: float = 7.0
var _own_surge: bool = false
var _time: float = 0.0
var _spin: float = 1.0
var _rings: Array[Node3D] = []
var _core: MeshInstance3D
var _core_mat: ShaderMaterial
var _floor_mat: ShaderMaterial
var _beam: MeshInstance3D
var _beam_mat: ShaderMaterial
var _light: OmniLight3D
var _label: Label3D
var _tip_mat: StandardMaterial3D

func _ready() -> void:
	add_to_group("blade_target")
	_time = randf() * 10.0
	_build()
	_apply_look(0.0)

func get_hit_center() -> Vector3:
	return global_position + Vector3(0.0, 1.75, 0.0)

func take_hit(_damage: float) -> void:
	if state != READY:
		return
	alive = false
	triggered.emit(self)

func is_ready() -> bool:
	return state == READY

## Called by the car on every anchor when a surge starts. `own` = this is the anchor that was slashed (it fires the beam).
func begin_surge(duration: float, recharge: float, own: bool) -> void:
	state = SURGING
	alive = false
	_t = 0.0
	_surge_dur = maxf(duration, 0.1)
	_recharge_dur = maxf(recharge, 0.1)
	_own_surge = own
	if _beam != null:
		_beam.visible = own

func _build() -> void:
	var kit := Kit.new()
	kit.mats = mats
	var body := kit.collide_under(self, "AnchorBody")
	body.name = "AnchorBody"
	var m := mats
	_tip_mat = Mats.lamp(calm_color, 2.4)
	kit.no_shadow(_tip_mat)
	# Hex plinth in two tiers with a hazard band, service hatches and bolts.
	kit.yprism(m.hull_dark, Kit.ngon(1.3, 6), Vector3.ZERO, 0.0, 0.36, Kit.ngon(1.22, 6))
	kit.yprism(m.hazard, Kit.ngon(1.33, 6), Vector3.ZERO, 0.05, 0.17)
	kit.yprism(m.hull, Kit.ngon(1.22, 6), Vector3.ZERO, 0.36, 0.42, Kit.ngon(1.14, 6))
	kit.yprism(m.hull_light, Kit.ngon(0.92, 6), Vector3.ZERO, 0.42, 0.62, Kit.ngon(0.84, 6))
	for k in 6:
		var a := TAU * float(k) / 6.0
		var d := Vector3(cos(a), 0.0, sin(a))
		kit.bolt(m.chrome, d * 1.05 + Vector3(0.0, 0.42, 0.0), 0.05)
		var e := TAU * (float(k) + 0.5) / 6.0
		var ed := Vector3(cos(e), 0.0, sin(e))
		kit.box(_tip_mat, ed * 1.06 + Vector3(0.0, 0.27, 0.0), Vector3(0.5, 0.05, 0.03), 0.0, Basis(Vector3.UP, PI * 0.5 - e))
		# Floor conduits running out from the plinth (flush, visual only).
		if k % 2 == 0:
			kit.bevel_box(m.hull_dark, ed * 2.0 + Vector3(0.0, 0.03, 0.0), Vector3(0.34, 0.06, 1.7), 0.025, Basis(Vector3.UP, PI * 0.5 - e))
			kit.box(_tip_mat, ed * 2.0 + Vector3(0.0, 0.063, 0.0), Vector3(0.05, 0.012, 1.5), 0.0, Basis(Vector3.UP, PI * 0.5 - e))
	# Column with field coils.
	kit.tube(m.hull, Vector3(0.0, 0.62, 0.0), Vector3(0.0, 1.18, 0.0), 0.34, 0.22, 12)
	kit.ring(m.copper, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.78, 0.0)), 0.33, 0.04, 16, 6)
	kit.ring(m.copper, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.92, 0.0)), 0.29, 0.04, 16, 6)
	kit.ring(m.copper, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.06, 0.0)), 0.26, 0.04, 16, 6)
	# Three claws cradling the core.
	for k in 3:
		var a2 := TAU * float(k) / 3.0 + PI / 6.0
		var d2 := Vector3(cos(a2), 0.0, sin(a2))
		var p0 := d2 * 0.62 + Vector3(0.0, 0.6, 0.0)
		var p1 := d2 * 1.12 + Vector3(0.0, 1.5, 0.0)
		var p2 := d2 * 0.98 + Vector3(0.0, 2.25, 0.0)
		var p3 := d2 * 0.62 + Vector3(0.0, 2.62, 0.0)
		kit.beam(m.hull, p0, p1, 0.16, 0.2, 0.04)
		kit.beam(m.hull, p1, p2, 0.14, 0.18, 0.04)
		kit.beam(m.hull_light, p2, p3, 0.1, 0.14, 0.03)
		kit.bevel_box(m.hull_dark, p1, Vector3(0.26, 0.26, 0.26), 0.05)
		kit.ball(_tip_mat, p3, 0.085, 8, 6)
		kit.tube(m.copper, p0 + Vector3(0.0, 0.1, 0.0) + d2 * 0.12, p1 + d2 * 0.1, 0.03, -1.0, 6)
	kit.commit(self, "AnchorGeo")
	kit.solid_cyl(Vector3(0.0, 0.31, 0.0), 1.2, 0.62)
	kit.solid_cyl(Vector3(0.0, 1.5, 0.0), 0.45, 1.9)
	# Core.
	_core = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.36
	sm.height = 0.72
	_core.mesh = sm
	_core_mat = Mats.plasma(calm_color, 1.6)
	_core.material_override = _core_mat
	_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_core.position = Vector3(0.0, 1.75, 0.0)
	add_child(_core)
	# Gimbal rings.
	var radii := [0.5, 0.62, 0.74]
	for i in 3:
		var pivot := Node3D.new()
		pivot.position = _core.position
		add_child(pivot)
		var rk := Kit.new()
		rk.ring(m.chrome, Transform3D.IDENTITY, radii[i], 0.028, 28, 6)
		for q in 4:
			var qa := TAU * float(q) / 4.0
			rk.bevel_box(m.hull_light, Vector3(cos(qa), 0.0, sin(qa)) * float(radii[i]), Vector3(0.09, 0.09, 0.09), 0.02)
		rk.commit(pivot, "Ring", false)
		pivot.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		_rings.append(pivot)
	# Charge ring painted on the deck.
	var floor_ring := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(5.4, 5.4)
	floor_ring.mesh = qm
	_floor_mat = Mats.holo_ring(calm_color)
	floor_ring.material_override = _floor_mat
	floor_ring.rotation.x = -PI * 0.5
	floor_ring.position.y = 0.035
	floor_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_ring)
	# Surge beam to the ceiling rail.
	_beam = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.16
	cm.bottom_radius = 0.26
	cm.height = maxf(beam_top - 1.9, 1.0)
	cm.cap_top = false
	cm.cap_bottom = false
	_beam.mesh = cm
	_beam_mat = Mats.energy(surge_color, 2.2, 0.5, 6.0)
	_beam.material_override = _beam_mat
	_beam.position = Vector3(0.0, 1.9 + cm.height * 0.5, 0.0)
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam.visible = false
	add_child(_beam)
	_light = OmniLight3D.new()
	_light.position = Vector3(0.0, 2.1, 0.0)
	_light.omni_range = 11.0
	_light.light_energy = 2.2
	_light.shadow_enabled = false
	add_child(_light)
	_label = Label3D.new()
	_label.position = Vector3(0.0, 3.25, 0.0)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 40
	_label.pixel_size = 0.0055
	_label.outline_size = 8
	_label.no_depth_test = false
	if label_font != null:
		_label.font = label_font
	add_child(_label)

func _process(delta: float) -> void:
	_time += delta
	var target_spin := 1.0
	var mix := 0.0
	match state:
		SURGING:
			_t += delta
			target_spin = 5.0
			mix = 1.0
			if _t >= _surge_dur:
				state = RECHARGING
				_t = 0.0
				if _beam != null:
					_beam.visible = false
		RECHARGING:
			_t += delta
			target_spin = 0.15 + 0.6 * clampf(_t / _recharge_dur, 0.0, 1.0)
			if _t >= _recharge_dur:
				state = READY
				alive = true
	_spin = lerpf(_spin, target_spin, clampf(delta * 3.0, 0.0, 1.0))
	for i in _rings.size():
		var r := _rings[i]
		var w := _spin * (0.9 + 0.5 * float(i))
		r.rotate_object_local(Vector3(1.0, 0.0, 0.0), delta * w)
		r.rotate_y(delta * w * 0.6)
	_core.position.y = 1.75 + sin(_time * 1.7) * 0.05
	_core.scale = Vector3.ONE * (1.0 + 0.06 * sin(_time * 6.0) * (2.0 if state == SURGING else 1.0))
	_apply_look(mix)

func _apply_look(surge_mix: float) -> void:
	var col := calm_color.lerp(surge_color, surge_mix)
	var power := 1.6
	var fill := 0.0
	var text := "GRAVITON ANCHOR\nSLASH TO SURGE"
	if state == SURGING:
		power = 2.6 if _own_surge else 1.2
		text = "GRAVITY SURGE %d" % int(ceilf(maxf(_surge_dur - _t, 0.0)))
	elif state == RECHARGING:
		var k := clampf(_t / _recharge_dur, 0.0, 1.0)
		power = 0.25 + 0.5 * k
		fill = k
		text = "RECHARGING %d%%" % int(k * 100.0)
	var v := Vector3(col.r, col.g, col.b)
	_core_mat.set_shader_parameter("color", v)
	_core_mat.set_shader_parameter("power", power)
	_core_mat.set_shader_parameter("speed", 3.0 if state == SURGING else 1.0)
	_floor_mat.set_shader_parameter("color", v * (0.9 if state != RECHARGING else 0.55))
	_floor_mat.set_shader_parameter("fill", fill)
	_tip_mat.emission = col
	_tip_mat.emission_energy_multiplier = 0.5 + power
	_light.light_color = Color(col.r, col.g, col.b).clamp()
	_light.light_energy = 0.6 + power * (1.0 + 0.15 * sin(_time * 9.0))
	if _label != null:
		_label.text = text
		_label.modulate = Color(col.r, col.g, col.b).clamp().lightened(0.35)
