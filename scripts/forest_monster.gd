extends Node3D
## Forest Monster: the Biodome Forest's miniboss (jungle_car_1). A moss-and-bark treant behemoth: the project's Mixamo Mutant rig and
## clips, re-skinned in living bark (monster_bark.gdshader; the Mutant's crystal mask becomes glowing knots) and dressed with branch
## antlers, a glowing heart-knot, bark pauldrons and moss. It sleeps standing among the trees until Space Nomad comes close or strikes
## it, roars awake, then hunts him with four attacks. Dec 15: attacks play faster (attack_speed), the floor warning markers are hidden
## (show_attack_markers) and every attack tracks him: the swipe turns and steps after him up to the blow, the leap retargets in the
## air, the root lanes aim at him through the stomp and then bend toward him as they grow, the spores lead his movement and home in.
##   SWIPE   a wide clawing sweep in front of it (wedge marker)
##   SLAM    leaps onto the spot he stands on (circle marker) and sends a shockwave ring out (jump it)
##   ROOTS   stamps, and lanes of root spikes burst out of the ground toward him (strip markers)
##   SPORES  roars a volley of spore pods that burst where they land (circle markers)
## A miniboss, not a boss: the script is not *_boss.gd (so no CONDUCTOR SLAIN), and it wears its own nameplate bar instead of the small
## floating one. It never pays Data Chips itself: the car drops forest_miniboss_chip_reward_min..max when `defeated` fires.

signal defeated(enemy: Node3D)
signal hit_player(source: Node3D)

const MixamoModel := preload("res://scripts/mixamo_model.gd")
const Mats := preload("res://scripts/biodome_materials.gd")
const MeshKit := preload("res://scripts/biodome_mesh.gd")
const Terrain := preload("res://scripts/biodome_terrain.gd")
const BossEffectTelegraphs := preload("res://scripts/boss_effect_telegraphs.gd")
const MODEL := "res://animations/mixamo/mutant/Mutant.fbx"
const CLIPS := "res://assets/enemies/mutant/mutant_clips.res"
const SKIN := "res://animations/mixamo/mutant/Mutant_0.png"
const CRYSTALS := "res://assets/enemies/mutant/mutant_crystals.png"
const BASE_HEIGHT := 3.4 ## metres at forest_miniboss_scale 1
const HEALTH_BAR_NAME := "EnemyHealthBar" ## the small floating bar enemy_health_bars.gd adds; this one has its nameplate instead
const GLOW := Color(0.35, 1.0, 0.4)
## clip, second it starts from, second the blow lands, second the attack is over
const ATTACKS := {
	"SWIPE": {"clip": "swipe", "from": 0.0, "hit": 1.22, "end": 2.2},
	"SLAM": {"clip": "leap", "from": 0.0, "hit": 1.5, "end": 3.0},
	"ROOTS": {"clip": "stomp", "from": 0.0, "hit": 2.02, "end": 2.9},
	"SPORES": {"clip": "roar", "from": 0.8, "hit": 2.1, "end": 3.7},
}
const DAMAGE := {"SWIPE": 20.0, "SLAM": 25.0, "WAVE": 15.0, "ROOTS": 20.0, "SPORES": 12.0}

enum State { DORMANT, WAKE, CHASE, ATTACK, RECOVER, DEAD }

# set by the car before add_child
var player: Node3D
var layout ## biodome_layout.gd: ground height and walkable floor
var solids: Array = [] ## [centre, radius] of trees, boulders, logs: it walks round them
var enemy_element: String = "Earth"
var max_hp: float = 30.0
var hp: float = 30.0
var alive: bool = true
var monster_scale: float = 1.0
var move_speed: float = 2.4
var wake_range: float = 13.0
var attack_cooldown: float = 1.1
var display_name: String = "FOREST MONSTER"
var font: Font
var contact_damage: float = 20.0 ## damage of the blow that just landed (the car reads it on hit_player)
# tracking / speed (pushed in by jungle_car_1.gd, see its Forest Monster exports)
var attack_speed: float = 1.2 ## attack clips play this much faster (1 = original timing)
var show_attack_markers: bool = false ## floor warning markers (wedge, leap circle, root lanes, spore spots); the shockwave ring always shows
var track_turn_speed: float = 240.0 ## degrees per second it turns toward Space Nomad while winding up any attack
var swipe_step_speed: float = 3.0 ## m/s it steps after Space Nomad while winding up the swipe (0 = stands still)
var slam_max_leap: float = 9.0 ## longest leap of the SLAM (m)
var slam_track_until: float = 0.2 ## clip seconds before landing when the leap stops following Space Nomad
var root_homing: float = 70.0 ## degrees per second each root lane bends toward Space Nomad as it grows
var spore_lead: float = 0.8 ## 0..1: how far ahead of Space Nomad's movement the spore volley aims
var spore_homing: float = 3.0 ## m/s the spore landing spots drift after Space Nomad while in flight

@export_group("Effect Telegraphs")
@export var telegraph_effects_enabled: bool = true
@export var show_exact_target_markers: bool = false
@export_range(0.0, 2.0, 0.05) var telegraph_effect_intensity: float = 1.0
@export var telegraph_timing_multipliers: Dictionary = {"SWIPE": 0.88, "SLAM": 1.25, "ROOTS": 1.1, "SPORES": 1.32}
var _fx: Node3D
var _pose_pitch: float = 0.0
var _pose_yaw: float = 0.0
var _pose_roll: float = 0.0
var _pose_dip: float = 0.0

func _tele_k(move: String) -> float:
	return maxf(float(telegraph_timing_multipliers.get(move, 1.0)), 0.1)

func _set_bio_color(col: Color) -> void:
	if _bark != null:
		_bark.set_shader_parameter("glow_col", col)
	for m in _glow_mats:
		m.albedo_color = col
		if m.emission_enabled:
			m.emission = col
	if _core_light != null:
		_core_light.light_color = col

func _reset_windup_pose() -> void:
	_pose_pitch = 0.0
	_pose_yaw = 0.0
	_pose_roll = 0.0
	_pose_dip = 0.0

func _windup_seconds(a: String) -> float:
	var row: Dictionary = ATTACKS[a]
	return (float(row.hit) - float(row.from)) / (maxf(attack_speed, 0.1) / _tele_k(a))

func _telegraph_attack(a: String) -> void:
	if _fx == null:
		return
	var dur := _windup_seconds(a)
	var f := _forward()
	match a:
		"SWIPE": # emerald bio-green claw sparks + lateral forest gale + feral snarl
			_set_bio_color(Color(0.25, 1.0, 0.42))
			_fx.limb_arc_sparks(self, Vector3(-0.45 * _u, 0.55 * _h, 0.15 * _u), Vector3(-0.7, 0.4, -0.4), dur, "sea", 0.95 * _u)
			_fx.sweep_air(global_position, f, 1.0, 1.95 * _u, 160.0, dur, "sea", 1.1 * _u)
			_fx.windup_sfx(global_position, "feral_snarl", 0.88, -2.5)
		"SLAM": # molten amber sap pulse + launch updraft + deep earth rumble
			_set_bio_color(_fx.theme_light("amber"))
			_fx.body_aura_pulse(self, _h * 0.55, dur, "amber", 4)
			_fx.updraft(global_position, 1.1 * _u, minf(dur, 1.1), "amber")
			_fx.windup_sfx(global_position, "sub_rumble", 0.80, -2.5)
		"ROOTS": # crimson thorn-blood stomp halo + 3-lane ground gust + pressurized root hiss
			_set_bio_color(_fx.theme_light("crimson"))
			_fx.halo_flare(self, Vector3(0.2 * _u, 0.38 * _h, 0.2 * _u), dur, "crimson", 1.0 * _u, 9.0)
			_fx.lane_gust(global_position, f, 9.5 * _u, 1.8 * _u, dur, "crimson")
			_fx.windup_sfx(global_position, "hydraulic_hiss", 0.72, -2.5)
		"SPORES": # toxic chartreuse-venom vortex drawing spores into its antler crown + deep bellow inhale
			_set_bio_color(_fx.theme_light("venom"))
			_fx.vortex_pull(self, Vector3(0.0, _h * 0.78, 0.25 * _u), dur, "venom", 2.3 * _u)
			_fx.windup_sfx(global_position, "bellow_inhale", 0.76, -2.0)

var state: int = State.DORMANT
var attack_name: String = ""
var _t: float = 0.0
var _u: float = 1.0 ## size factor (1 at the default height)
var _h: float = BASE_HEIGHT
var _rig: Node3D
var _anim: AnimationPlayer
var _skel: Skeleton3D
var _unit: float = 1.0
var _bark: ShaderMaterial
var _glow_mats: Array[StandardMaterial3D] = []
var _core_light: OmniLight3D
var _flash_tween: Tween
var _atk: Dictionary = {}
var _hit_done: bool = false
var _cool: float = 0.0
var _bag: Array = []
var _leap_from := Vector3.ZERO
var _leap_to := Vector3.ZERO
var _tele_mat: ShaderMaterial
var _marks: Array[MeshInstance3D] = []
var _lanes: Array = [] ## [{dir, len, mark, spikes, fired}]
var _pods: Array = [] ## [{node, from, to, t, dur, mark, done}]
var _waves: Array = [] ## [{node, t, hit}]
var _spike_mesh: ArrayMesh
var _pod_mesh: ArrayMesh
var _plate: Node3D
var _plate_fill: MeshInstance3D
var _plate_trail: MeshInstance3D
var _trail_hp: float = 0.0
var _bar_w: float = 1.6
var _stuck_t: float = 0.0
var _roots_hit: bool = false ## one root strike per ROOTS attack, however many lanes catch him
var _dead_t: float = 0.0

func _ready() -> void:
	add_to_group("blade_target")
	child_entered_tree.connect(_hide_small_health_bar)
	_u = maxf(monster_scale, 0.3)
	_h = BASE_HEIGHT * _u
	hp = max_hp
	_trail_hp = hp
	_build_model()
	_tele_mat = Mats.telegraph()
	_spike_mesh = _make_spike()
	_pod_mesh = _make_pod()
	_build_plate()
	if ResourceLoader.exists("res://scripts/enemy_body.gd"):
		load("res://scripts/enemy_body.gd").register(self, {"pinned": true, "radius": 0.85 * _u, "height": _h})
	_play("breathe", 0.35, 0.0)
	_fx = BossEffectTelegraphs.new()
	add_child(_fx)
	_fx.setup("earth", telegraph_effects_enabled, telegraph_effect_intensity, false)
	_ground()

func _hide_small_health_bar(n: Node) -> void:
	if String(n.name).begins_with(HEALTH_BAR_NAME) and n is Node3D:
		(n as Node3D).visible = false

## Hooks for enemy_body.gd: immovable, and gone once it falls.
func _body_pinned() -> bool:
	return true

func _body_active() -> bool:
	return alive

# ---------------------------------------------------------------- model

func _build_model() -> void:
	_rig = Node3D.new()
	_rig.name = "Rig"
	add_child(_rig)
	var inst := (load(MODEL) as PackedScene).instantiate() as Node3D
	var holder := MixamoModel.fit(inst, _h)
	_rig.add_child(holder)
	for old in inst.find_children("*", "AnimationPlayer", true, false):
		old.free()
	_anim = AnimationPlayer.new()
	inst.add_child(_anim)
	_anim.add_animation_library(&"", load(CLIPS) as AnimationLibrary)
	_skel = MixamoModel.skeleton_of(inst)
	_unit = (holder.transform * MixamoModel.relative(_skel, inst)).basis.get_scale().x
	_bark = Mats.shader("monster_bark", {"skin_tex": load(SKIN), "knot_mask": load(CRYSTALS), "bark_a": Mats.tex("bark_a.png"),
		"bark_n": Mats.tex("bark_n.png"), "turf_a": Mats.tex("turf_a.png"), "noise_tex": Mats.tex("foam.png"), "glow_col": GLOW, "glow": 0.25, "moss": 0.45})
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		mi.extra_cull_margin = 4.0
		for s in mi.mesh.get_surface_count():
			mi.set_surface_override_material(s, _bark)
	_dress()

func _socket(short_name: String) -> Node3D:
	var b := MixamoModel.bone(_skel, short_name)
	if b < 0:
		return null
	var ba := BoneAttachment3D.new()
	ba.bone_name = _skel.get_bone_name(b)
	_skel.add_child(ba)
	var s := Node3D.new()
	s.scale = Vector3.ONE / maxf(_unit, 1e-5)
	ba.add_child(s)
	return s

func _glow_mat(energy: float) -> StandardMaterial3D:
	var m := Mats.neon(GLOW, energy).duplicate() as StandardMaterial3D
	_glow_mats.append(m)
	return m

## Branch antlers, glowing eyes and heart-knot, bark pauldrons with moss, and spurs on the forearms.
func _dress() -> void:
	var u := _u
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var bark := Mats.bark(0.8, 0.4, 0.0, Color(0.62, 0.5, 0.4))
	var leaves := Mats.leaf_card("Tree_Leaves.png", Color(0.75, 0.92, 0.65))
	var moss := Mats.plant(0.0, Color.BLACK, 0.6)
	moss.set_shader_parameter("fringe", 1.0)
	var head := _socket("Head")
	if head != null:
		var wood := []
		var leaf := []
		for sx: float in [-1.0, 1.0]:
			var main := PackedVector3Array([Vector3(0.07 * sx, 0.16, -0.02), Vector3(0.17 * sx, 0.34, -0.07), Vector3(0.24 * sx, 0.52, -0.04), Vector3(0.36 * sx, 0.7, -0.12), Vector3(0.42 * sx, 0.84, -0.1)])
			for i in main.size():
				main[i] *= u
			wood = MeshKit.merge(wood, MeshKit.tube(MeshKit.smooth(main, 3), 0.055 * u, 0.012 * u, 7, Color(1, 1, 1, 1), 0.15, rng.randi()))
			for f in [[1, Vector3(0.12 * sx, 0.2, 0.06)], [2, Vector3(-0.04 * sx, 0.26, 0.04)], [3, Vector3(0.16 * sx, 0.12, 0.05)]]:
				var a: Vector3 = main[f[0]]
				var b: Vector3 = a + (f[1] as Vector3) * u
				wood = MeshKit.merge(wood, MeshKit.tube(PackedVector3Array([a, a.lerp(b, 0.5) + Vector3(0, 0.03, 0) * u, b]), 0.026 * u, 0.008 * u, 5, Color(1, 1, 1, 1), 0.1, rng.randi()))
				leaf = MeshKit.merge(leaf, MeshKit.leaf_clump(rng, Vector3(0.11, 0.08, 0.11) * u, 9, 0.11 * u, Color(1, 1, 1), b))
			leaf = MeshKit.merge(leaf, MeshKit.leaf_clump(rng, Vector3(0.13, 0.09, 0.13) * u, 12, 0.12 * u, Color(1, 1, 1), main[4]))
		_mesh(head, wood, bark)
		_mesh(head, leaf, leaves)
		# eyes and a beard of moss
		for sx: float in [-1.0, 1.0]:
			var eye := MeshInstance3D.new()
			eye.mesh = MeshKit.commit(MeshKit.boulder(rng.randi(), Vector3(0.028, 0.018, 0.018) * u, 1, 0.05, 0.0), _glow_mat(5.0))
			eye.position = Vector3(0.055 * sx, 0.1, 0.13) * u
			head.add_child(eye)
		_mesh(head, _moss_beard(rng, Vector3(0, 0.0, 0.12) * u, 0.32 * u, 7), moss)
	var chest := _socket("Spine2")
	if chest != null:
		var core := MeshInstance3D.new()
		core.mesh = MeshKit.commit(MeshKit.boulder(rng.randi(), Vector3(0.075, 0.095, 0.05) * u, 1, 0.18, 0.0), _glow_mat(4.0))
		core.position = Vector3(0.0, 0.08, 0.2) * u
		chest.add_child(core)
		_core_light = OmniLight3D.new()
		_core_light.light_color = GLOW
		_core_light.light_energy = 0.9
		_core_light.omni_range = 3.2 * u
		_core_light.position = Vector3(0.0, 0.08, 0.45) * u
		chest.add_child(_core_light)
	for side in ["Left", "Right"]:
		var sh := _socket(side + "Arm")
		if sh != null:
			var plate := MeshKit.boulder(rng.randi(), Vector3(0.2, 0.13, 0.17) * u, 2, 0.32, 0.0)
			var sx := -1.0 if side == "Left" else 1.0
			_mesh(sh, plate, bark, Transform3D(Basis(Vector3.FORWARD, 0.4 * sx), Vector3(0.0, 0.06, 0.0) * u))
			var twig := PackedVector3Array([Vector3(0, 0.1, -0.05) * u, Vector3(0.02, 0.28, -0.1) * u, Vector3(0.0, 0.42, -0.06) * u])
			_mesh(sh, MeshKit.tube(twig, 0.03 * u, 0.008 * u, 5), bark)
			_mesh(sh, MeshKit.leaf_clump(rng, Vector3(0.09, 0.07, 0.09) * u, 8, 0.1 * u, Color(1, 1, 1), twig[2]), leaves)
			_mesh(sh, _moss_beard(rng, Vector3(0, -0.02, 0) * u, 0.3 * u, 6), moss)
		var fa := _socket(side + "ForeArm")
		if fa != null:
			for k in 2:
				var base := Vector3(0.05 * (1 if k == 0 else -1), 0.12 + k * 0.1, 0.02) * u
				var spur := PackedVector3Array([base, base + Vector3(0.06 * (1 if k == 0 else -1), 0.05, -0.04) * u, base + Vector3(0.12 * (1 if k == 0 else -1), 0.04, -0.08) * u])
				_mesh(fa, MeshKit.tube(spur, 0.03 * u, 0.006 * u, 5), bark)

func _mesh(parent: Node3D, arr: Array, mat: Material, xf := Transform3D.IDENTITY) -> void:
	if arr.is_empty():
		return
	var mi := MeshInstance3D.new()
	mi.mesh = MeshKit.commit(arr, mat)
	mi.transform = xf
	parent.add_child(mi)

func _moss_beard(rng: RandomNumberGenerator, at: Vector3, length: float, n: int) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var yaw := rng.randf() * TAU
		var side := Vector3(cos(yaw), 0.0, sin(yaw))
		var top := at + Vector3(rng.randf_range(-0.08, 0.08), 0.0, rng.randf_range(-0.04, 0.04)) * _u
		var w := rng.randf_range(0.05, 0.09) * _u
		var len := length * rng.randf_range(0.6, 1.1)
		var col := Color(0.3, 0.38, 0.17).lerp(Color(0.42, 0.46, 0.22), rng.randf())
		for k in 4:
			var t0 := float(k) / 4.0
			var t1 := float(k + 1) / 4.0
			var q := [top - side * w + Vector3(0, -len * t0, 0), top + side * w + Vector3(0, -len * t0, 0), top + side * w * 0.6 + Vector3(0, -len * t1, 0), top - side * w * 0.6 + Vector3(0, -len * t1, 0)]
			var uv := [Vector2(0, t0), Vector2(1, t0), Vector2(1, t1), Vector2(0, t1)]
			for v in [0, 1, 2, 0, 2, 3]:
				var c := col
				c.a = 0.3
				st.set_color(c)
				st.set_normal(side.cross(Vector3.UP))
				st.set_uv(uv[v])
				st.add_vertex(q[v])
	return st.commit_to_arrays()

func _make_spike() -> ArrayMesh:
	# a gnarled root spike, 1 m tall, curling slightly as it rises
	var pts := PackedVector3Array()
	for k in 7:
		var t := float(k) / 6.0
		pts.append(Vector3(sin(t * 2.2) * 0.08, t * 1.0 - 0.15, cos(t * 1.7) * 0.05 - 0.05))
	var arr := MeshKit.tube(pts, 0.17, 0.01, 7, Color(1, 1, 1, 1), 0.18, 5)
	return MeshKit.commit(arr, Mats.bark(0.6, 0.6, 0.0, Color(0.6, 0.48, 0.38)))

func _make_pod() -> ArrayMesh:
	var arr := MeshKit.boulder(11, Vector3(0.22, 0.26, 0.22), 1, 0.2, 0.0)
	return MeshKit.commit(arr, Mats.neon(Color(0.55, 1.0, 0.3), 2.2))

# ---------------------------------------------------------------- nameplate

func _build_plate() -> void:
	_plate = Node3D.new()
	_plate.name = "Nameplate"
	_plate.position = Vector3(0.0, _h + 0.55, 0.0)
	_plate.visible = false
	add_child(_plate)
	var lbl := Label3D.new()
	lbl.text = display_name
	if font != null:
		lbl.font = font
	lbl.font_size = 64
	lbl.pixel_size = 0.0045
	lbl.outline_size = 14
	lbl.modulate = Color(0.75, 1.0, 0.65)
	lbl.outline_modulate = Color(0.04, 0.08, 0.03)
	lbl.no_depth_test = true
	lbl.render_priority = 3
	lbl.position = Vector3(0.0, 0.2, 0.0)
	_plate.add_child(lbl)
	_plate.add_child(_quad(Vector2(_bar_w + 0.08, 0.16), Color(0.03, 0.04, 0.03), 0, 0.0))
	_plate_trail = _quad(Vector2(_bar_w, 0.1), Color(1.0, 0.92, 0.7), 1, 0.001)
	_plate.add_child(_plate_trail)
	_plate_fill = _quad(Vector2(_bar_w, 0.1), Color(0.42, 0.95, 0.32), 2, 0.002)
	_plate.add_child(_plate_fill)

func _quad(size: Vector2, col: Color, prio: int, z: float) -> MeshInstance3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = true
	m.albedo_color = col
	m.render_priority = prio
	var q := QuadMesh.new()
	q.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position.z = z
	return mi

func _update_plate(delta: float) -> void:
	if not _plate.visible:
		return
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		_plate.global_basis = cam.global_basis.orthonormalized()
	var mx := maxf(max_hp, 0.001)
	_trail_hp = maxf(hp, _trail_hp - mx * 0.6 * delta)
	for pair in [[_plate_fill, hp / mx], [_plate_trail, _trail_hp / mx]]:
		var q: MeshInstance3D = pair[0]
		var f := clampf(float(pair[1]), 0.0, 1.0)
		q.visible = f > 0.0
		q.scale.x = maxf(f, 0.001)
		q.position.x = -_bar_w * 0.5 * (1.0 - f)

# ---------------------------------------------------------------- helpers

func _play(clip: String, speed: float = 1.0, blend: float = 0.2, from: float = 0.0) -> void:
	if not _anim.has_animation(StringName(clip)):
		return
	_anim.speed_scale = 1.0
	_anim.play(StringName(clip), blend, speed)
	_anim.seek(from, true)

func _keep(clip: String, speed: float) -> void:
	if _anim.current_animation != clip:
		_anim.play(StringName(clip), 0.25, 1.0)
	_anim.speed_scale = speed

func _clip_t() -> float:
	return _anim.current_animation_position if _anim.current_animation != "" else 1.0e6

func _to_player() -> Vector3:
	if player == null or not is_instance_valid(player):
		return Vector3(0, 0, 1000)
	var d := player.global_position - global_position
	d.y = 0.0
	return d

func _forward() -> Vector3:
	return Vector3(sin(rotation.y), 0.0, cos(rotation.y))

func _face(dir: Vector3, delta: float, deg_per_s: float) -> void:
	if dir.length_squared() < 0.0001:
		return
	var a := wrapf(atan2(dir.x, dir.z) - rotation.y, -PI, PI)
	var m := deg_to_rad(deg_per_s) * delta
	rotation.y += clampf(a, -m, m)

func _height_at(p: Vector3) -> float:
	return layout.height(p.x, p.z) if layout != null else 0.0

func _ground() -> void:
	position.y = _height_at(position)

## Can the monster stand here? Inside the walkable floor, off the knoll and the spring hill, clear of trunks and boulders.
func _free(p: Vector3) -> bool:
	if layout != null:
		if not layout.walkable(p.x, p.z, 0.9 * _u):
			return false
		if layout.base_height(p.x, p.z) > 0.6:
			return false
	for s: Array in solids:
		var c: Vector3 = s[0]
		if Vector2(p.x - c.x, p.z - c.z).length() < float(s[1]) + 0.55 * _u:
			return false
	return true

## Steps toward `dir`, sliding round obstacles; returns how far it actually got.
func _step(dir: Vector3, dist: float) -> float:
	for a in [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5]:
		var d := dir.rotated(Vector3.UP, a)
		var p := position + d * dist
		if _free(p):
			position.x = p.x
			position.z = p.z
			_ground()
			return dist * cos(a)
	return 0.0

func _player_grounded() -> bool:
	return player is CharacterBody3D and (player as CharacterBody3D).is_on_floor()

func _hurt(kind: String) -> void:
	if player == null or not is_instance_valid(player):
		return
	contact_damage = DAMAGE[kind]
	hit_player.emit(self)

func _mark(size: Vector2, at: Vector3, yaw: float, half: float, strip: bool, wave: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = size
	mi.mesh = pm
	var m := _tele_mat.duplicate() as ShaderMaterial
	m.set_shader_parameter("half_angle", half)
	m.set_shader_parameter("strip", strip)
	m.set_shader_parameter("wave", wave)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	mi.visible = wave
	add_child(mi)
	mi.global_transform = Transform3D(Basis(Vector3.UP, yaw), at + Vector3(0, 0.06, 0))
	return mi

func _set_fill(mi: MeshInstance3D, f: float) -> void:
	if is_instance_valid(mi):
		(mi.material_override as ShaderMaterial).set_shader_parameter("fill", clampf(f, 0.0, 1.0))

func _clear_marks() -> void:
	for m in _marks:
		if is_instance_valid(m):
			m.queue_free()
	_marks.clear()

# ---------------------------------------------------------------- main loop

func _process(delta: float) -> void:
	_update_plate(delta)
	_update_lanes(delta)
	_update_pods(delta)
	_update_waves(delta)
	var pulse := 0.8 + 0.2 * sin(Time.get_ticks_msec() * 0.004)
	if _core_light != null:
		_core_light.light_energy = (0.9 if state != State.DORMANT else 0.25) * pulse * (1.0 if alive else 0.0)
	if not alive:
		_dead_t += delta
		if _dead_t > 6.0:
			position.y -= delta * 0.5
			if _dead_t > 10.0:
				queue_free()
		return
	_t += delta
	_cool -= delta
	if _rig != null:
		var pk := clampf(delta * 9.0, 0.0, 1.0)
		_rig.rotation.x = lerpf(_rig.rotation.x, _pose_pitch, pk)
		_rig.rotation.y = lerpf(_rig.rotation.y, _pose_yaw, pk)
		_rig.rotation.z = lerpf(_rig.rotation.z, _pose_roll, pk)
		_rig.position.y = lerpf(_rig.position.y, -_pose_dip, pk)
	match state:
		State.DORMANT:
			if _to_player().length() < wake_range:
				wake()
		State.WAKE:
			_face(_to_player(), delta, 70.0)
			if _clip_t() >= 4.6:
				_enter(State.CHASE)
		State.CHASE:
			_update_chase(delta)
		State.ATTACK:
			_update_attack(delta)
		State.RECOVER:
			_keep("breathe", 1.4)
			_face(_to_player(), delta, 60.0)
			if _t >= attack_cooldown * 0.6:
				_enter(State.CHASE)

func _enter(s: int) -> void:
	state = s
	_t = 0.0
	if s in [State.CHASE, State.RECOVER]:
		_reset_windup_pose()
		_set_bio_color(GLOW)

func wake() -> void:
	if state != State.DORMANT or not alive:
		return
	_plate.visible = true
	_bark.set_shader_parameter("glow", 1.0)
	for m in _glow_mats:
		m.emission_energy_multiplier *= 1.6
	_play("roar", 1.0, 0.3)
	_enter(State.WAKE)

func _update_chase(delta: float) -> void:
	var to := _to_player()
	var dist := to.length()
	_face(to, delta, 110.0)
	if _cool <= 0.0:
		var pick := _next_attack(dist)
		if pick != "":
			_start_attack(pick)
			return
	if dist > 2.4 * _u:
		var got := _step(_forward().lerp(to.normalized(), 0.6).normalized(), move_speed * delta)
		_keep("walk", clampf(move_speed / (1.15 * _u), 0.5, 2.0))
		_stuck_t = _stuck_t + delta if got < move_speed * delta * 0.2 else 0.0
		if _stuck_t > 1.2 and _cool <= 0.4:
			_stuck_t = 0.0
			_start_attack("SPORES" if dist > 6.0 else "ROOTS")
	else:
		_keep("breathe", 1.0)

func _next_attack(dist: float) -> String:
	var options: Array = []
	if dist < 3.3 * _u:
		options = ["SWIPE", "SWIPE", "ROOTS"]
	elif dist < 10.0:
		options = ["SLAM", "ROOTS", "SPORES"]
	elif dist < 16.0:
		options = ["SPORES"]
	if options.is_empty():
		return ""
	# the bag keeps it from repeating itself too much
	_bag = _bag.filter(func(x): return options.has(x))
	if _bag.is_empty():
		_bag = options.duplicate()
		_bag.shuffle()
	return _bag.pop_back()

func _start_attack(a: String) -> void:
	attack_name = a
	_atk = ATTACKS[a]
	_hit_done = false
	_enter(State.ATTACK)
	_play(_atk.clip, maxf(attack_speed, 0.1) / _tele_k(a), 0.15, _atk.from)
	_telegraph_attack(a)
	var to := _to_player()
	match a:
		"SWIPE":
			var r := 1.95 * _u
			_marks.append(_mark(Vector2(r, r) * 2.0, position, rotation.y, deg_to_rad(80.0), false, false))
		"SLAM":
			_leap_from = position
			_leap_to = _slam_target()
			_marks.append(_mark(Vector2(1.7, 1.7) * 2.0 * _u, _leap_to, 0.0, 3.3, false, false))
		"ROOTS":
			_roots_hit = false
			var base := atan2(to.x, to.z)
			for k in 3:
				var yaw := base + (k - 1) * deg_to_rad(24.0)
				var d := Vector3(sin(yaw), 0, cos(yaw))
				var len := 9.5 * _u
				var mid := position + d * (len * 0.5 + 0.8 * _u)
				mid.y = _height_at(mid)
				var lane_mark := _mark(Vector2(1.2 * _u, len), mid, yaw, 3.3, true, false)
				_lanes.append({"dir": d, "len": len, "mark": lane_mark, "from": position + d * 0.8 * _u, "spikes": [], "t": -1.0, "done": 0, "hit": false, "off": (k - 1) * deg_to_rad(24.0)})
		"SPORES":
			pass

## Where the SLAM lands: Space Nomad's current spot (seen from where the leap started), clamped to slam_max_leap.
func _slam_target() -> Vector3:
	var to := Vector3(0, 0, 1000)
	if player != null and is_instance_valid(player):
		to = player.global_position - _leap_from
		to.y = 0.0
	var target := _leap_from + to.normalized() * clampf(to.length() - 0.6 * _u, 0.0, slam_max_leap)
	if not _free(target):
		target = _nearest_free(target)
	target.y = _height_at(target)
	return target

## Points the waiting root lanes at Space Nomad (keeping their fan spread).
func _aim_lanes() -> void:
	var to := _to_player()
	var base := atan2(to.x, to.z)
	for l: Dictionary in _lanes:
		if float(l.t) >= 0.0:
			continue
		var yaw := base + float(l.off)
		var d := Vector3(sin(yaw), 0, cos(yaw))
		l.dir = d
		l.from = position + d * 0.8 * _u
		if is_instance_valid(l.mark):
			var mid: Vector3 = position + d * (float(l.len) * 0.5 + 0.8 * _u)
			mid.y = _height_at(mid) + 0.06
			(l.mark as MeshInstance3D).global_transform = Transform3D(Basis(Vector3.UP, yaw), mid)

## Space Nomad's flat velocity (zero if unknown).
func _player_velocity() -> Vector3:
	if player == null or not is_instance_valid(player):
		return Vector3.ZERO
	var v = player.get("velocity")
	if v is Vector3:
		return Vector3(v.x, 0.0, v.z)
	return Vector3.ZERO

func _nearest_free(p: Vector3) -> Vector3:
	for r in [0.8, 1.6, 2.4, 3.2]:
		for k in 8:
			var q: Vector3 = p + Vector3(cos(TAU * k / 8.0), 0, sin(TAU * k / 8.0)) * r
			if _free(q):
				return q
	return position

func _update_attack(delta: float) -> void:
	var ct := _clip_t()
	var from: float = _atk.from
	var hit: float = _atk.hit
	var f := clampf((ct - from) / maxf(hit - from, 0.01), 0.0, 1.0)
	_anim.speed_scale = (maxf(attack_speed, 0.1) / _tele_k(attack_name)) if not _hit_done else maxf(attack_speed, 0.1)
	if not _hit_done:
		match attack_name:
			"SWIPE": # side-coiled claw rake
				_pose_pitch = 0.10 * f
				_pose_yaw = -0.36 * f
				_pose_roll = 0.14 * f
				_pose_dip = 0.10 * f
			"SLAM": # deep leap squat while grounded, overhead arch in flight
				var squat := clampf((ct - from) / maxf(0.62 - from, 0.01), 0.0, 1.0) if ct < 0.62 else 0.0
				_pose_pitch = 0.22 * squat if ct < 0.62 else -0.14
				_pose_yaw = 0.0
				_pose_roll = 0.0
				_pose_dip = 0.24 * squat
			"ROOTS": # towering leg-stamp rear-back
				_pose_pitch = -0.16 * f
				_pose_yaw = 0.12 * f
				_pose_roll = -0.18 * f
				_pose_dip = 0.0
			"SPORES": # chest-skyward antler bellow
				_pose_pitch = -0.26 * f
				_pose_yaw = 0.0
				_pose_roll = 0.07 * sin(_t * 16.0) * f
				_pose_dip = -0.05 * f
	for m in _marks:
		_set_fill(m, f)
	for l: Dictionary in _lanes:
		if float(l.t) < 0.0:
			_set_fill(l.mark, f)
	match attack_name:
		"SWIPE":
			if ct < hit - 0.12:
				var to_p := _to_player()
				_face(to_p, delta, track_turn_speed)
				if swipe_step_speed > 0.0 and to_p.length() > 1.6 * _u:
					_step(_forward(), swipe_step_speed * delta)
				if not _marks.is_empty():
					_marks[0].global_rotation.y = rotation.y
					_marks[0].global_position = position + Vector3(0, 0.06, 0)
			if not _hit_done and ct >= hit:
				_hit_done = true
				_reset_windup_pose()
				_set_bio_color(GLOW)
				_clear_marks()
				var to := _to_player()
				var ang := absf(wrapf(atan2(to.x, to.z) - rotation.y, -PI, PI))
				if to.length() < 1.95 * _u + 0.35 and ang < deg_to_rad(82.0):
					_hurt("SWIPE")
		"SLAM":
			if ct < 0.62:
				_face(_to_player(), delta, track_turn_speed)
			if ct < hit - slam_track_until:
				_leap_to = _slam_target()
				if not _marks.is_empty():
					_marks[0].global_position = _leap_to + Vector3(0, 0.06, 0)
			if ct >= 0.62 and ct < hit:
				var t := clampf((ct - 0.62) / (hit - 0.62), 0.0, 1.0)
				var p := _leap_from.lerp(_leap_to, smoothstep(0.0, 1.0, t))
				position = Vector3(p.x, lerpf(_leap_from.y, _leap_to.y, t) + sin(t * PI) * 1.4 * _u, p.z)
				_face(_leap_to - _leap_from, delta, 200.0)
			if not _hit_done and ct >= hit:
				_hit_done = true
				_reset_windup_pose()
				_set_bio_color(GLOW)
				position = _leap_to
				_clear_marks()
				if _to_player().length() < 1.7 * _u + 0.3:
					_hurt("SLAM")
				var ring := _mark(Vector2(2.0, 2.0), _leap_to, 0.0, 3.3, false, true)
				_waves.append({"node": ring, "t": 0.0, "hit": false, "at": _leap_to})
				_dust(_leap_to, 26, 1.4 * _u)
		"ROOTS":
			if not _hit_done:
				_face(_to_player(), delta, track_turn_speed)
				_aim_lanes()
			if not _hit_done and ct >= hit:
				_hit_done = true
				_reset_windup_pose()
				_set_bio_color(GLOW)
				for l: Dictionary in _lanes:
					l.t = 0.0
				_dust(position + _forward() * 0.8 * _u, 14, 0.9 * _u)
		"SPORES":
			_face(_to_player(), delta, track_turn_speed)
			if not _hit_done and ct >= hit:
				_hit_done = true
				_reset_windup_pose()
				_set_bio_color(GLOW)
				_launch_spores()
	if ct >= float(_atk.end) or (_anim.current_animation == "" and _hit_done):
		_clear_marks()
		_cool = attack_cooldown
		_enter(State.RECOVER)

func _launch_spores() -> void:
	var to := _to_player()
	var target := position + to + _player_velocity() * 0.95 * clampf(spore_lead, 0.0, 1.0)
	if layout != null and not layout.walkable(target.x, target.z, 0.0):
		target = position + to
	var n := 4 if max_hp <= 0.0 or hp > max_hp * 0.5 else 6
	var mouth := position + Vector3(0, _h * 0.85, 0) + _forward() * 0.4 * _u
	for k in n:
		var spot := target
		if k > 0:
			var a := TAU * float(k) / float(n - 1) + randf() * 0.5
			spot = target + Vector3(cos(a), 0, sin(a)) * randf_range(1.6, 3.4)
		if layout != null and not layout.walkable(spot.x, spot.z, 0.0):
			spot = target.lerp(position, 0.3)
		spot.y = _height_at(spot)
		var pod := MeshInstance3D.new()
		pod.mesh = _pod_mesh
		pod.top_level = true
		add_child(pod)
		pod.global_position = mouth
		var mk := _mark(Vector2(2.8, 2.8), spot, 0.0, 3.3, false, false)
		_pods.append({"node": pod, "from": mouth, "to": spot, "t": 0.0, "dur": (0.95 + 0.12 * k) / maxf(attack_speed, 0.1), "mark": mk, "off": spot - target})

func _update_pods(delta: float) -> void:
	for p: Dictionary in _pods.duplicate():
		p.t = float(p.t) + delta
		var u := clampf(float(p.t) / float(p.dur), 0.0, 1.0)
		if u < 0.8 and spore_homing > 0.0 and alive and player != null and is_instance_valid(player):
			var want: Vector3 = player.global_position + (p.off as Vector3)
			var cur: Vector3 = p.to
			var flat := Vector3(want.x - cur.x, 0.0, want.z - cur.z)
			var nxt := cur + flat.limit_length(spore_homing * delta)
			if layout == null or layout.walkable(nxt.x, nxt.z, 0.0):
				nxt.y = _height_at(nxt)
				p.to = nxt
				if is_instance_valid(p.mark):
					(p.mark as MeshInstance3D).global_position = nxt + Vector3(0, 0.06, 0)
		var a: Vector3 = p.from
		var b: Vector3 = p.to
		if is_instance_valid(p.node):
			(p.node as Node3D).global_position = a.lerp(b, u) + Vector3(0, sin(u * PI) * 3.2, 0)
			(p.node as Node3D).rotation += Vector3(3.0, 2.0, 0.0) * delta
		_set_fill(p.mark, u)
		if u >= 1.0:
			if is_instance_valid(p.node):
				p.node.queue_free()
			if is_instance_valid(p.mark):
				p.mark.queue_free()
			_spore_burst(b)
			if alive and player != null and is_instance_valid(player):
				var d := player.global_position - b
				if Vector2(d.x, d.z).length() < 1.45 and d.y < 1.6:
					_hurt("SPORES")
			_pods.erase(p)

func _update_lanes(delta: float) -> void:
	for l: Dictionary in _lanes.duplicate():
		if float(l.t) < 0.0:
			continue
		l.t = float(l.t) + delta
		var spacing := 0.85 * _u
		var count := int(float(l.len) / spacing)
		var due := mini(int(float(l.t) / 0.045) + 1, count)
		if not l.has("head"):
			l.head = (l.from as Vector3) - (l.dir as Vector3) * spacing * 0.5
		if root_homing > 0.0 and alive and int(l.done) < count and player != null and is_instance_valid(player):
			var tp: Vector3 = player.global_position - (l.head as Vector3)
			tp.y = 0.0
			if tp.length() > 0.5:
				var cur_yaw := atan2((l.dir as Vector3).x, (l.dir as Vector3).z)
				var turn := clampf(wrapf(atan2(tp.x, tp.z) - cur_yaw, -PI, PI), -deg_to_rad(root_homing) * delta, deg_to_rad(root_homing) * delta)
				l.dir = Vector3(sin(cur_yaw + turn), 0, cos(cur_yaw + turn))
		while int(l.done) < due:
			var i: int = l.done
			var p: Vector3 = (l.head as Vector3) + (l.dir as Vector3) * spacing
			l.head = Vector3(p.x, 0.0, p.z)
			p += Vector3(-(l.dir as Vector3).z, 0, (l.dir as Vector3).x) * randf_range(-0.25, 0.25) * _u
			p.y = _height_at(p)
			var sp := MeshInstance3D.new()
			sp.mesh = _spike_mesh
			sp.top_level = true
			add_child(sp)
			var s := randf_range(1.0, 1.6) * _u
			sp.global_transform = Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(Vector3(s, 0.01, s)), p)
			(l.spikes as Array).append([sp, s, float(l.t)])
			l.done = i + 1
			if alive and not _roots_hit and player != null and is_instance_valid(player):
				var d := player.global_position - p
				if Vector2(d.x, d.z).length() < 0.75 * _u and d.y < 1.2:
					_roots_hit = true
					_hurt("ROOTS")
		# spikes shoot up, hold, and sink back
		for e: Array in l.spikes:
			var sp: MeshInstance3D = e[0]
			if not is_instance_valid(sp):
				continue
			var age: float = float(l.t) - float(e[2])
			var hgt := clampf(age / 0.12, 0.0, 1.0) * (1.0 - clampf((age - 1.1) / 0.4, 0.0, 1.0))
			var s: float = e[1]
			sp.global_basis = Basis(sp.global_basis.get_rotation_quaternion()).scaled(Vector3(s, maxf(hgt * s * 1.5, 0.01), s))
		if float(l.t) > 0.9 and is_instance_valid(l.mark):
			l.mark.queue_free()
		if float(l.t) > 0.045 * count + 1.6:
			for e: Array in l.spikes:
				if is_instance_valid(e[0]):
					(e[0] as Node).queue_free()
			_lanes.erase(l)

func _update_waves(delta: float) -> void:
	for w: Dictionary in _waves.duplicate():
		w.t = float(w.t) + delta
		var r := 1.0 + float(w.t) * 9.0 * _u
		var ring: MeshInstance3D = w.node
		if is_instance_valid(ring):
			ring.scale = Vector3(r, 1.0, r)
			(ring.material_override as ShaderMaterial).set_shader_parameter("strength", 1.0 - clampf(float(w.t) / 0.65, 0.0, 1.0))
		if alive and not bool(w.hit) and player != null and is_instance_valid(player):
			var d := player.global_position - (w.at as Vector3)
			var pd := Vector2(d.x, d.z).length()
			if absf(pd - r) < 0.55 and _player_grounded() and pd > 1.7 * _u + 0.3:
				w.hit = true
				_hurt("WAVE")
		if float(w.t) > 0.65:
			if is_instance_valid(ring):
				ring.queue_free()
			_waves.erase(w)

# ---------------------------------------------------------------- effects

func _puff_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = Terrain._puff_tex()
	m.albedo_color = col
	return m

func _burst(at: Vector3, n: int, col: Color, size: float, speed: float, life: float, grav: float) -> void:
	var cp := CPUParticles3D.new()
	cp.one_shot = true
	cp.emitting = false
	cp.amount = n
	cp.lifetime = life
	cp.explosiveness = 0.95
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = _puff_mat(col)
	cp.mesh = q
	cp.direction = Vector3.UP
	cp.spread = 70.0
	cp.initial_velocity_min = speed * 0.4
	cp.initial_velocity_max = speed
	cp.gravity = Vector3(0, -grav, 0)
	cp.scale_amount_min = 0.6
	cp.scale_amount_max = 1.4
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.9))
	g.set_color(1, Color(1, 1, 1, 0.0))
	cp.color_ramp = g
	cp.top_level = true
	get_parent().add_child(cp)
	cp.global_position = at + Vector3(0, 0.3, 0)
	cp.emitting = true
	get_tree().create_timer(life + 0.3).timeout.connect(cp.queue_free)

func _dust(at: Vector3, n: int, size: float) -> void:
	_burst(at, n, Color(0.55, 0.47, 0.36), size, 3.0, 1.0, 2.0)

func _spore_burst(at: Vector3) -> void:
	_burst(at, 22, Color(0.6, 1.0, 0.35), 0.9, 2.4, 1.2, -0.3)

# ---------------------------------------------------------------- damage

func get_hit_center() -> Vector3:
	var to := _to_player()
	var out := to.normalized() * minf(0.55 * _u, to.length())
	return global_position + out + Vector3(0.0, 1.2, 0.0)

func take_hit(damage: float) -> void:
	if not alive:
		return
	if state == State.DORMANT:
		wake()
	hp = maxf(hp - damage, 0.0)
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.tween_method(func(v: float) -> void: _bark.set_shader_parameter("flash", v), 1.0, 0.0, 0.22)
	_burst(get_hit_center(), 8, Color(0.5, 0.4, 0.28), 0.35, 3.0, 0.6, 6.0)
	if hp <= 0.0:
		_die()

func _die() -> void:
	alive = false
	state = State.DEAD
	remove_from_group("blade_target")
	_reset_windup_pose()
	_set_bio_color(GLOW)
	if _fx != null:
		_fx.stop_all()
	_clear_marks()
	for l: Dictionary in _lanes:
		if is_instance_valid(l.mark):
			l.mark.queue_free()
	_plate.visible = false
	_play("dying", 1.0, 0.2)
	_bark.set_shader_parameter("glow", 0.0)
	for m in _glow_mats:
		m.emission_energy_multiplier = 0.15
	_burst(global_position + Vector3(0, _h * 0.4, 0), 30, Color(0.4, 0.9, 0.35), 0.8, 2.0, 1.6, -0.4)
	defeated.emit(self)
