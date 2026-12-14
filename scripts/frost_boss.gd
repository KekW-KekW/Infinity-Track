extends Node3D
## LORD OF SNOW: Frozen-element boss of frost_car_1, a towering king in frost-plate armour (the Mixamo "Paladin J Nordstrom" knight,
## no horns) with a fur mantle, an ice crown, a navy cape and an ice halberd, asleep on his ice throne until his guard is beaten.
##   DORMANT  - slumped on the throne like a statue sealed in ice: frost breath, ice glints, cannot be hurt, no health bar.
##   wake()   - the ice cracks off, he grips his halberd, stands, walks down the dais and roars (awakened fires: show the bar).
##   Moves (melee and ground slam only, every hit is an area and the car adds Chilled + Slow):
##     HALBERD CLEAVE - overhead cleave into a wedge in front of him (wedge marker fills during the wind-up).
##     FROST SWEEP    - wide horizontal sweep around him (almost a full circle; jump it or stay outside).
##     GROUND SLAM    - leaps at the player and smashes the deck: a blast disc, then a shockwave ring out to slam_aoe_radius
##                      that can be jumped (or rolled through).
## Joins "blade_target" (alive / get_hit_center() / take_hit()) so the Laser Light Blade hits him through Elements.blade_hit.
## The car pushes every tunable in before add_child and applies damage, Chilled and Slow when hit_player fires.
## Clips: assets/enemies/lord_of_snow/lord_of_snow_clips.res (built by scripts/tools/build_lord_of_snow.gd).

signal defeated(enemy: Node3D)
signal hit_player(source: Node3D, damage_fraction: float)
signal hp_changed(hp: float, max_hp: float)
signal attack_started(attack_name: String)
signal shake(strength: float)
signal awakened

enum State { DORMANT, WAKING, RISING, DESCEND, ROAR, PACE, WINDUP, STRIKE, RECOVER, DEAD }
enum Atk { CLEAVE, SWEEP, SLAM }

const MixamoModel := preload("res://scripts/mixamo_model.gd")
const Look := preload("res://scripts/frozen_look.gd")
const Mats := preload("res://scripts/broken_car_materials.gd")
const Kit := preload("res://scripts/lost_city_meshes.gd")
const CLIPS_PATH := "res://assets/enemies/lord_of_snow/lord_of_snow_clips.res"
const MARK_SHADER := "res://assets/enemies/abominable/frost_mark.gdshader"
const WAVE_SHADER := "res://assets/enemies/abominable/frost_wave.gdshader"
const FUR_SHADER := "res://assets/enemies/abominable/yeti_fur.gdshader"
const ARMOR_SHADER := "res://assets/frost_throne/lord_armor.gdshader"
const CLOTH_SHADER := "res://assets/frost_throne/banner.gdshader"
const FUR_SHELLS := 8
const ICE := Color(0.6, 1.7, 2.4)
## Halberd in the right hand: offset (model units, hand space) and rotation (degrees) that line the shaft up with the grip.
const GRIP_OFFSET := Vector3(0.0, 0.08, 0.02)
const GRIP_ROT := Vector3(0.0, 0.0, 90.0)
## Where along the shaft the hand holds it (metres from the butt).
const GRIP_AT := 1.55

var player: Node3D
var enemy_element: String = "Frozen"
## Frozen: takes Chill visuals but is never frozen solid / shattered by Elements.
var freeze_immune: bool = true
var max_hp: float = 60.0
var hp: float = 60.0
var alive: bool = true
## Asleep on the throne: the blade glances off, the car hides the boss bar.
var dormant: bool = true
## Body radius for the car's blade reach check.
var hit_radius: float = 1.2
var move_speed: float = 2.4
## Wind-up before each blow (the marker fills over this time).
var charge_time: float = 1.0
var recover_time: float = 1.0
## Standing height in metres.
var model_scale: float = 4.2
var melee_aoe_radius: float = 5.5
var slam_aoe_radius: float = 7.5
var cleave_half_angle_deg: float = 65.0
var sweep_half_angle_deg: float = 150.0
## Longest leap of the Ground Slam (metres).
var slam_leap_max: float = 7.0
## Walkable area (x, z) and solid round things to walk around: [Vector2 centre, radius].
var bounds: Rect2 = Rect2(-4.0, -22.0, 10.5, 32.0)
var obstacles: Array = []
## The foot of the throne dais he walks down to when he wakes (y = 0 there).
var descend_to: Vector3 = Vector3.ZERO
## Where his halberd stands planted while he sleeps (world).
var halberd_rest: Transform3D = Transform3D.IDENTITY

var state: int = State.DORMANT
var _t: float = 0.0
var _atk: int = Atk.CLEAVE
var _atk_count: int = 0
var _lock_dir: Vector3 = Vector3.FORWARD
var _leap_from: Vector3
var _leap_vec: Vector3
var _hit_done: bool = false
var _pace_time: float = 1.0
var _start_y: float = 0.0
var _rise_from: Vector3

var _lib: AnimationLibrary
var _anim: AnimationPlayer
var _skel: Skeleton3D
var _holder: Node3D
var _k: float = 1.0 # metres per model unit
var _armor: ShaderMaterial
var _fur_mats: Array[ShaderMaterial] = []
var _halberd: Node3D
var _hand: BoneAttachment3D
var _head: BoneAttachment3D
var _breath: CPUParticles3D
var _mist: CPUParticles3D
var _sleep_ice: Array[Node3D] = []
var _eye_mat: StandardMaterial3D
var _glow: OmniLight3D
var _mark: MeshInstance3D
var _mark_mat: ShaderMaterial
var _waves: Array = []
var _flash_tween: Tween
var _voice: AudioStreamPlayer3D
static var _snd: Dictionary = {}

func _ready() -> void:
	add_to_group("blade_target")
	# Body collision (enemy_body.gd): a solid, unpushable body sized from the model; minions slide round it.
	preload("res://scripts/enemy_body.gd").register(self, {"pinned": true})
	hp = max_hp
	_build_model()
	_mark_mat = ShaderMaterial.new()
	_mark_mat.shader = load(MARK_SHADER)
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.0, 2.0)
	_mark = MeshInstance3D.new()
	_mark.mesh = pm
	_mark.material_override = _mark_mat
	_mark.top_level = true
	_mark.visible = false
	_mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mark)
	_glow = OmniLight3D.new()
	_glow.light_color = Color(0.5, 0.85, 1.0)
	_glow.light_energy = 0.6
	_glow.omni_range = 7.0
	_glow.position = Vector3(0.0, model_scale * 0.6, 0.6)
	add_child(_glow)
	_voice = AudioStreamPlayer3D.new()
	_voice.unit_size = 18.0
	_voice.max_distance = 80.0
	add_child(_voice)
	_make_sounds()
	_start_y = position.y
	_enter_dormant()
	hp_changed.emit(hp, max_hp)

# ---------------------------------------------------------------- model

func _build_model() -> void:
	_lib = load(CLIPS_PATH) as AnimationLibrary
	var inst := (load(String(_lib.get_meta("model"))) as PackedScene).instantiate() as Node3D
	_k = model_scale / maxf(float(_lib.get_meta("height", 1.8)), 0.01)
	_holder = MixamoModel.fit(inst, model_scale)
	add_child(_holder)
	for old in inst.find_children("*", "AnimationPlayer", true, false):
		old.free()
	_anim = AnimationPlayer.new()
	inst.add_child(_anim)
	_anim.add_animation_library(&"", _lib)
	_anim.playback_default_blend_time = 0.25
	_skel = MixamoModel.skeleton_of(inst)
	_armor = ShaderMaterial.new()
	_armor.shader = load(ARMOR_SHADER)
	_armor.set_shader_parameter("grime", Mats.tex("grime"))
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		mi.material_overlay = _armor
	_head = _attach("Head")
	_hand = _attach("RightHand")
	var chest := _attach("Spine2")
	_build_visor(_head)
	_build_crown(_head)
	_build_mantle(chest)
	_build_halberd()

## A bone attachment whose child `content` is in world metres, facing the bone's own axes.
func _attach(bone_short: String) -> BoneAttachment3D:
	var b := MixamoModel.bone(_skel, bone_short)
	var at := BoneAttachment3D.new()
	at.bone_name = _skel.get_bone_name(b)
	_skel.add_child(at)
	var content := Node3D.new()
	content.name = "content"
	at.add_child(content)
	# Scale is fixed up once the attachment knows its global transform.
	content.scale = Vector3.ONE / maxf(_world_scale(), 0.0001)
	return at

func _world_scale() -> float:
	# skeleton -> holder chain is built but not in the tree yet; read the static transforms.
	var xf := MixamoModel.relative(_skel, _holder) # skeleton inside the model
	return _holder.scale.y * xf.basis.get_scale().y

func _content(at: BoneAttachment3D) -> Node3D:
	return at.get_node("content") as Node3D

func _mesh_node(parent: Node3D, mesh: Mesh, xf: Transform3D = Transform3D.IDENTITY) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = xf
	parent.add_child(mi)
	return mi

## Two cold eyes behind the visor slit.
func _build_visor(head: BoneAttachment3D) -> void:
	_eye_mat = StandardMaterial3D.new()
	_eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_eye_mat.albedo_color = Color(0.5, 1.6, 2.4)
	var s := SphereMesh.new()
	s.radius = 0.035 * _k
	s.height = 0.03 * _k
	for x in [-0.035, 0.035]:
		var e := _mesh_node(_content(head), s, Transform3D(Basis.IDENTITY, Vector3(x * _k, 0.1 * _k, 0.1 * _k)))
		e.material_override = _eye_mat
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_breath = Look.breath(_content(head), Vector3(0.0, 0.06 * _k, 0.16 * _k))
	_breath.scale_amount_max = 2.6
	_breath.scale_amount_min = 1.2

## Crown of ice spikes rising round the top of the helm (no horns).
func _build_crown(head: BoneAttachment3D) -> void:
	var m := Kit.new(77)
	m.use("ice")
	var top := 0.2 * _k
	var ring_r := 0.105 * _k
	m.cyl(Vector3(0.0, top - 0.02 * _k, 0.0), ring_r * 1.08, 0.045 * _k, 16, ring_r * 1.02, 0.008 * _k)
	for i in 9:
		var a := TAU * float(i) / 9.0
		var front := cos(a) # +z = face
		var h := (0.11 + 0.13 * maxf(front, 0.0) + 0.04 * float(i % 2)) * _k
		var r := (0.028 + 0.01 * maxf(front, 0.0)) * _k
		m.push(Transform3D(Basis(Vector3(cos(a + PI * 0.5), 0.0, -sin(a + PI * 0.5)), -0.18), Vector3(sin(a) * ring_r, top, cos(a) * ring_r)))
		m.lathe(PackedVector2Array([Vector2(r, 0.0), Vector2(r * 0.85, h * 0.35), Vector2(r * 0.45, h * 0.75), Vector2(0.0, h)]), 5)
		m.pop()
	var crown := _mesh_node(_content(head), m.commit("main", {"ice": Mats.ice({"glow": 0.9})}))
	crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Fur mantle over the shoulders (shell fur, like the Abominable Snowman's coat) and a frosted navy cape down the back.
func _build_mantle(chest: BoneAttachment3D) -> void:
	var m := Kit.new(5)
	m.use("fur")
	var y0 := 0.13 * _k
	# A stole that hugs the neck and drapes down over the shoulder plates (shoulders sit at about 0.17 k out).
	m.push(Transform3D(Basis.from_scale(Vector3(1.2, 1.0, 0.85)), Vector3(0.0, y0, -0.016 * _k)))
	var prof := PackedVector2Array()
	for q in [Vector2(0.072, 0.03), Vector2(0.095, -0.012), Vector2(0.15, -0.035), Vector2(0.195, -0.07), Vector2(0.21, -0.045), Vector2(0.18, 0.012), Vector2(0.125, 0.055), Vector2(0.085, 0.07), Vector2(0.072, 0.03)]:
		prof.append(q * _k)
	m.lathe(prof, 28, true)
	m.pop()
	var base := m.commit("main", {})
	var fur_mesh := _with_rest(base)
	var shader := load(FUR_SHADER) as Shader
	var under := StandardMaterial3D.new()
	under.albedo_color = Color(0.36, 0.42, 0.5)
	under.roughness = 1.0
	_mesh_node(_content(chest), fur_mesh).material_override = under
	for k in FUR_SHELLS:
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("shell", float(k + 1) / FUR_SHELLS)
		mat.set_shader_parameter("fur_length", 0.05 * _k)
		mat.set_shader_parameter("density", 70.0)
		_fur_mats.append(mat)
		var shell := _mesh_node(_content(chest), fur_mesh)
		shell.material_override = mat
		shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Cape: a heavy sheet from under the mantle at the back, falling to the calves.
	var c := Kit.new(6)
	c.use("cloth")
	var nu := 8
	var nv := 10
	var pts := PackedVector3Array()
	var w := 0.42 * _k
	var length := 1.05 * _k
	for i in nu + 1:
		var u := float(i) / nu
		for j in nv + 1:
			var v := float(j) / nv
			var x := (u - 0.5) * lerpf(w, w * 1.35, v)
			# Wraps round the back at the top, hangs in loose folds lower down.
			var curl := -cos((u - 0.5) * PI) * lerpf(0.13, 0.07, v) * _k
			var folds := sin(u * TAU * 2.5) * 0.03 * _k * smoothstep(0.1, 0.8, v)
			pts.append(Vector3(x, y0 + 0.05 * _k - v * length, -0.1 * _k - v * 0.14 * _k + curl + folds))
	c.patch(pts, nu, nv, Vector2.ONE, true)
	var cloth := ShaderMaterial.new()
	cloth.shader = load(CLOTH_SHADER)
	cloth.set_shader_parameter("grime", Mats.tex("grime"))
	cloth.set_shader_parameter("cloth", Color(0.09, 0.13, 0.22))
	cloth.set_shader_parameter("sway", 0.35)
	cloth.set_shader_parameter("seed", 3.0)
	cloth.set_shader_parameter("crest_on", false)
	_mesh_node(_content(chest), c.commit("main", {"cloth": cloth}))

## Kit mesh -> mesh with the rest position in CUSTOM0 and full fur length in COLOR.r (what yeti_fur.gdshader reads).
func _with_rest(base: ArrayMesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s in base.get_surface_count():
		var arr := base.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var rest := PackedFloat32Array()
		var cols := PackedColorArray()
		for v in verts:
			var q := v / _k * 2.2
			rest.append_array([q.x, q.y, q.z, 0.0])
			cols.append(Color(1, 1, 1, 1))
		arr[Mesh.ARRAY_CUSTOM0] = rest
		arr[Mesh.ARRAY_COLOR] = cols
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return out

## Ice halberd: dark steel shaft with cyan rune bands and a leather grip, ice axe blade, top spike and back hook. Local +Y up the
## shaft, blade edge towards +Z, butt at y = 0. While he sleeps it stands planted beside the throne.
func _build_halberd() -> void:
	var L := 5.2 * model_scale / 4.2
	var m := Kit.new(9)
	m.use("metal", Color(0.16, 0.2, 0.26))
	m.cyl(Vector3(0.0, 0.25, 0.0), 0.05, L - 1.2, 8)
	m.use("leather", Color(0.18, 0.12, 0.09))
	for k in 10:
		m.cyl(Vector3(0.0, GRIP_AT - 0.55 + k * 0.11, 0.0), 0.062, 0.08, 8, 0.058)
	m.use("rune")
	for y in [0.9, 2.9, 3.35, L - 0.95]:
		m.cyl(Vector3(0.0, y, 0.0), 0.07, 0.06, 10)
	m.use("metal", Color(0.3, 0.36, 0.44))
	m.cyl(Vector3(0.0, L - 0.98, 0.0), 0.09, 0.34, 8, 0.07, 0.02) # socket
	m.cyl(Vector3(0.0, 0.0, 0.0), 0.075, 0.25, 8, 0.05) # butt cap
	m.use("ice")
	m.push(Transform3D(Basis.IDENTITY, Vector3(0.0, L - 0.66, 0.0)))
	m.lathe(PackedVector2Array([Vector2(0.075, 0.0), Vector2(0.09, 0.12), Vector2(0.05, 0.5), Vector2(0.0, 0.92)]), 6) # top spike
	m.pop()
	m.push(Transform3D(Basis(Vector3.RIGHT, PI), Vector3(0.0, 0.0, 0.0)))
	m.lathe(PackedVector2Array([Vector2(0.05, 0.0), Vector2(0.03, 0.18), Vector2(0.0, 0.42)]), 5) # butt spike
	m.pop()
	# Axe blade: crescent outline in the YZ plane, extruded thin along X.
	var blade := PackedVector2Array()
	for i in 13:
		var a := lerpf(-1.05, 1.05, float(i) / 12.0)
		blade.append(Vector2(0.18 + 0.62 * cos(a), L - 0.82 + 0.62 * sin(a)))
	blade.append(Vector2(0.12, L - 0.62))
	blade.append(Vector2(0.06, L - 0.75))
	blade.append(Vector2(0.06, L - 0.95))
	blade.append(Vector2(0.12, L - 1.06))
	m.push(Transform3D(Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0)), Vector3(0.025, 0.0, 0.0)))
	m.prism(blade, 0.0, 0.05, 0.012)
	m.pop()
	# Back hook.
	var hook := PackedVector2Array([Vector2(-0.06, L - 0.92), Vector2(-0.28, L - 0.86), Vector2(-0.46, L - 1.08), Vector2(-0.3, L - 0.92), Vector2(-0.06, L - 0.78)])
	m.push(Transform3D(Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0)), Vector3(0.02, 0.0, 0.0)))
	m.prism(hook, 0.0, 0.04, 0.01)
	m.pop()
	var rune := StandardMaterial3D.new()
	rune.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rune.albedo_color = Color(0.4, 1.5, 2.3)
	var metal := StandardMaterial3D.new()
	metal.vertex_color_use_as_albedo = true
	metal.metallic = 0.85
	metal.roughness = 0.32
	var leather := StandardMaterial3D.new()
	leather.vertex_color_use_as_albedo = true
	leather.roughness = 0.8
	_halberd = Node3D.new()
	_halberd.name = "Halberd"
	var mesh := _mesh_node(_halberd, m.commit("main", {"metal": metal, "leather": leather, "rune": rune, "ice": Mats.ice({"glow": 1.1})}))
	mesh.position.y = -GRIP_AT
	add_child(_halberd)
	_halberd.top_level = true

func _plant_halberd() -> void:
	if _halberd.get_parent() != self:
		_halberd.reparent(self)
	_halberd.top_level = true
	_halberd.global_transform = halberd_rest.translated_local(Vector3(0.0, GRIP_AT, 0.0))

func _grip_halberd(blend: float) -> void:
	var hand := _content(_hand)
	if _halberd.get_parent() != hand:
		_halberd.reparent(hand, true)
		_halberd.top_level = false
	var target := Transform3D(Basis.from_euler(GRIP_ROT * PI / 180.0), GRIP_OFFSET * _k)
	if blend <= 0.0:
		_halberd.transform = target
		return
	var tw := create_tween()
	tw.tween_property(_halberd, "transform", target, blend).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

# ---------------------------------------------------------------- helpers

func _player_ok() -> bool:
	return player != null and is_instance_valid(player) and bool(player.get("controls_enabled"))

func _flat_to_player() -> Vector3:
	if player == null or not is_instance_valid(player):
		return Vector3.ZERO
	var p := player.global_position - global_position
	p.y = 0.0
	return p

func _facing() -> Vector3:
	return Vector3(sin(rotation.y), 0.0, cos(rotation.y))

func _face(dir: Vector3, delta: float, speed: float = 5.0) -> void:
	if dir.length_squared() > 0.0001:
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), clampf(speed * delta, 0.0, 1.0))

func _play(clip: StringName, speed: float = 1.0, blend: float = -1.0) -> void:
	_anim.play(clip, blend)
	_anim.speed_scale = speed

func _clip(clip: StringName) -> Animation:
	return _lib.get_animation(clip)

func _clip_meta(clip: StringName, key: String, fallback: Variant) -> Variant:
	var a := _clip(clip)
	return a.get_meta(key, fallback) if a != null else fallback

## Metres per second the walk clip covers at normal speed.
func _walk_rate() -> float:
	var tr: Array = _clip_meta(&"walk", "travel", [0.0, 1.0, 1.2])
	return float(tr[2]) * _k / maxf(_clip(&"walk").length, 0.1)

func _keep_in_bounds() -> void:
	for o: Array in obstacles:
		var c: Vector2 = o[0]
		var need := float(o[1]) + hit_radius * 0.8
		var d := Vector2(position.x - c.x, position.z - c.y)
		if d.length() < need:
			var n := d.normalized() if d.length() > 0.01 else Vector2.RIGHT
			position.x = c.x + n.x * need
			position.z = c.y + n.y * need
	position.x = clampf(position.x, bounds.position.x, bounds.end.x)
	position.z = clampf(position.z, bounds.position.y, bounds.end.y)

func _set_charge(v: float) -> void:
	_armor.set_shader_parameter("charge", v)
	_glow.light_energy = 0.6 + v * 2.2

# ---------------------------------------------------------------- sleep / wake

func _enter_dormant() -> void:
	state = State.DORMANT
	dormant = true
	_armor.set_shader_parameter("statue", 1.0)
	_armor.set_shader_parameter("rune_glow", 0.0)
	_eye_mat.albedo_color = Color(0.25, 0.5, 0.7)
	_play(&"throne", 1.0, 0.0)
	_anim.seek(2.1, true)
	_anim.pause()
	_slump(true)
	_plant_halberd()
	_mist = Look.mist(self, Vector3(0.0, model_scale * 0.35, 0.0), model_scale * 0.22, 30)
	# Rime crystals grown over him while he slept: they burst off when he wakes.
	for q: Array in [["LeftArm", Vector3(0, 0.05, 0), Vector3(-0.3, 0, 0.6), 0.22], ["RightArm", Vector3(0, 0.05, 0), Vector3(-0.3, 0, -0.6), 0.2], ["LeftUpLeg", Vector3(0, 0.25, 0.08), Vector3(1.3, 0, 0.2), 0.16], ["RightUpLeg", Vector3(0, 0.3, 0.08), Vector3(1.3, 0, -0.3), 0.18], ["Head", Vector3(0, 0.12, -0.08), Vector3(-0.9, 0, 0), 0.14]]:
		var b := MixamoModel.bone(_skel, q[0])
		if b < 0:
			continue
		var at := BoneAttachment3D.new()
		at.bone_name = _skel.get_bone_name(b)
		_skel.add_child(at)
		var holder := Node3D.new()
		holder.scale = Vector3.ONE / maxf(_world_scale(), 0.0001)
		at.add_child(holder)
		Look.add_crystals(holder, (q[1] as Vector3) * _k, q[2], float(q[3]) * _k, _sleep_ice.size())
		_sleep_ice.append(at)

## Head bowed and shoulders sunk: the clip is paused, so these overrides stay until the next clip plays.
func _slump(on: bool) -> void:
	for q: Array in [["Head", Vector3(0.42, 0.0, 0.08)], ["Neck", Vector3(0.22, 0.0, 0.0)], ["Spine2", Vector3(0.12, 0.0, 0.0)]]:
		var b := MixamoModel.bone(_skel, q[0])
		if b < 0:
			continue
		var cur := _skel.get_bone_pose_rotation(b)
		if on:
			_skel.set_bone_pose_rotation(b, cur * Quaternion.from_euler(q[1]))

func is_dormant() -> bool:
	return dormant

## Starts the awakening: ice cracks off (shake), he grips the halberd and rises.
func wake() -> void:
	if state != State.DORMANT or not alive:
		return
	state = State.WAKING
	_t = 0.0
	_sfx("crack", -2.0)
	shake.emit(0.35)

func _update_waking(delta: float) -> void:
	# 1.2 s: the ice seal cracks and thaws, his eyes light up, then he moves.
	var u := clampf(_t / 1.2, 0.0, 1.0)
	_armor.set_shader_parameter("statue", 1.0 - u * u)
	_armor.set_shader_parameter("rune_glow", u)
	_eye_mat.albedo_color = Color(0.25, 0.5, 0.7).lerp(Color(0.6, 1.9, 2.6), u)
	_glow.light_energy = 0.6 + 2.0 * u
	if fmod(_t, 0.3) < delta:
		Look.burst(get_parent(), get_hit_center() + Vector3(randf_range(-1, 1), randf_range(-1.2, 1.2), randf_range(-1, 1)), false)
	if _t >= 1.2:
		for at in _sleep_ice:
			Look.burst(get_parent(), at.global_position, true)
			at.queue_free()
		_sleep_ice.clear()
		Look.burst(get_parent(), get_hit_center(), true)
		shake.emit(0.7)
		_sfx("crack", 2.0)
		if _mist != null:
			_mist.emitting = false
		state = State.RISING
		_t = 0.0
		_rise_from = position
		_play(&"rise", 0.85, 0.35)
		_grip_halberd(0.45)

func _update_rising(_delta: float) -> void:
	var tr: Array = _clip_meta(&"rise", "travel", [0.8, 1.9, 0.44])
	var pos := _anim.current_animation_position
	var u := clampf(inverse_lerp(float(tr[0]), float(tr[1]), pos), 0.0, 1.0)
	position = _rise_from + _facing() * float(tr[2]) * _k * u
	if not _anim.is_playing() or pos >= _clip(&"rise").length - 0.05:
		state = State.DESCEND
		_t = 0.0
		_rise_from = position
		_play(&"walk", 0.8, 0.3)

## Walks down the dais steps to its foot, then roars.
func _update_descend(delta: float) -> void:
	var to := descend_to - _rise_from
	to.y = 0.0
	var dist := to.length()
	var speed := _walk_rate() * 0.8
	var u := clampf(_t * speed / maxf(dist, 0.01), 0.0, 1.0)
	position = _rise_from + to * u
	position.y = lerpf(_rise_from.y, descend_to.y, smoothstep(0.0, 1.0, u))
	_face(to, delta, 4.0)
	if u >= 1.0:
		state = State.ROAR
		_t = 0.0
		dormant = false
		_play(&"roar", 1.0, 0.3)
		_sfx("roar", 4.0)
		shake.emit(1.0)
		Look.burst(get_parent(), global_position + Vector3(0.0, 0.5, 0.0), true)
		_frost_ring(global_position, slam_aoe_radius * 0.9, false)
		awakened.emit()

# ---------------------------------------------------------------- main loop

func _process(delta: float) -> void:
	_update_waves(delta)
	if not alive:
		return
	_t += delta
	match state:
		State.DORMANT:
			pass
		State.WAKING:
			_update_waking(delta)
		State.RISING:
			_update_rising(delta)
		State.DESCEND:
			_update_descend(delta)
		State.ROAR:
			_face(_flat_to_player(), delta, 2.0)
			if _t > 0.9 and _t < 1.6:
				shake.emit(0.25)
			if _t >= _clip(&"roar").length * 0.92:
				_enter_pace()
		State.PACE:
			_update_pace(delta)
		State.WINDUP, State.STRIKE:
			_update_attack(delta)
		State.RECOVER:
			_face(_flat_to_player(), delta, 2.0)
			if _t >= recover_time:
				_enter_pace()

func _enter_pace() -> void:
	state = State.PACE
	_t = 0.0
	_pace_time = randf_range(0.9, 1.7)
	_mark.visible = false
	_set_charge(0.0)
	_play(&"idle", 1.0, 0.3)

func _update_pace(delta: float) -> void:
	var to_p := _flat_to_player()
	var dist := to_p.length()
	_face(to_p, delta, 4.0)
	var want := melee_aoe_radius * 0.55
	if _player_ok() and dist > want:
		var speed := move_speed
		position += to_p.normalized() * speed * delta
		_keep_in_bounds()
		if _anim.current_animation != "walk":
			_play(&"walk", speed / maxf(_walk_rate(), 0.1), 0.25)
	elif _anim.current_animation != "idle":
		_play(&"idle", 1.0, 0.3)
	if not _player_ok() or _t < _pace_time:
		return
	if dist <= melee_aoe_radius * 0.85:
		_begin_attack(Atk.SLAM if _atk_count % 3 == 2 else (Atk.CLEAVE if _atk_count % 2 == 0 else Atk.SWEEP))
	elif _t > _pace_time + 1.2 or dist > melee_aoe_radius * 1.6:
		_begin_attack(Atk.SLAM) # too far to swing: leap at the player

# ---------------------------------------------------------------- attacks

func _clip_for(a: int) -> StringName:
	return [&"cleave", &"sweep", &"slam"][a]

func _begin_attack(a: int) -> void:
	_atk = a
	_atk_count += 1
	state = State.WINDUP
	_t = 0.0
	_hit_done = false
	var to_p := _flat_to_player()
	_lock_dir = to_p.normalized() if to_p.length_squared() > 0.01 else _facing()
	rotation.y = atan2(_lock_dir.x, _lock_dir.z)
	var clip := _clip_for(a)
	var hit_t := float(_clip_meta(clip, "hit", 0.6))
	# The clip reaches its blow exactly when the wind-up ends.
	var windup := charge_time * (1.25 if a == Atk.SLAM else 1.0)
	_play(clip, clampf(hit_t / maxf(windup, 0.05), 0.15, 1.0), 0.15)
	_sfx("charge", 0.0)
	match a:
		Atk.CLEAVE:
			attack_started.emit("HALBERD CLEAVE")
			_show_mark(global_position, melee_aoe_radius, cleave_half_angle_deg)
		Atk.SWEEP:
			attack_started.emit("FROST SWEEP")
			_show_mark(global_position, melee_aoe_radius * 1.05, sweep_half_angle_deg)
		Atk.SLAM:
			attack_started.emit("GROUND SLAM")
			_leap_from = global_position
			var reach := clampf(to_p.length() - 1.6, 0.0, slam_leap_max)
			_leap_vec = _lock_dir * reach
			var land := _leap_from + _leap_vec
			land.x = clampf(land.x, bounds.position.x, bounds.end.x)
			land.z = clampf(land.z, bounds.position.y, bounds.end.y)
			_leap_vec = land - _leap_from
			_leap_vec.y = 0.0
			_show_mark(land, slam_aoe_radius * 0.42, 180.0)

func _show_mark(at: Vector3, radius: float, half_deg: float) -> void:
	_mark_mat.set_shader_parameter("shape", 0)
	_mark_mat.set_shader_parameter("half_angle", deg_to_rad(half_deg) if half_deg < 179.0 else 4.0)
	_mark_mat.set_shader_parameter("fill", 0.0)
	_mark.global_rotation = Vector3(0.0, rotation.y, 0.0)
	_mark.scale = Vector3(radius, 1.0, radius)
	_mark.global_position = Vector3(at.x, 0.07, at.z)
	_mark.visible = true

func _update_attack(delta: float) -> void:
	var clip := _clip_for(_atk)
	var hit_t := float(_clip_meta(clip, "hit", 0.6))
	var pos := _anim.current_animation_position if _anim.is_playing() else _clip(clip).length
	if state == State.WINDUP:
		var u := clampf(pos / maxf(hit_t, 0.01), 0.0, 1.0)
		_mark_mat.set_shader_parameter("fill", u)
		_set_charge(u)
		if _atk != Atk.SLAM:
			_face(_lock_dir, delta, 3.0)
	if _atk == Atk.SLAM:
		var tr: Array = _clip_meta(&"slam", "travel", [0.13, 1.67, 4.0])
		var lu := clampf(inverse_lerp(float(tr[0]), minf(float(tr[1]), hit_t), pos), 0.0, 1.0)
		var p := _leap_from + _leap_vec * smoothstep(0.0, 1.0, lu)
		position.x = p.x
		position.z = p.z
		_keep_in_bounds()
	if state == State.WINDUP and pos >= hit_t:
		state = State.STRIKE
		_anim.speed_scale = 1.0
		_mark.visible = false
		_set_charge(0.0)
		_strike()
	elif state == State.STRIKE and (not _anim.is_playing() or pos >= _clip(clip).length - 0.08):
		state = State.RECOVER
		_t = 0.0
		_play(&"idle", 1.0, 0.35)

func _strike() -> void:
	_sfx("hit", 0.0)
	var fwd := _facing()
	match _atk:
		Atk.CLEAVE:
			_swing_fx(melee_aoe_radius, cleave_half_angle_deg)
			shake.emit(0.45)
			if _in_wedge(melee_aoe_radius, cleave_half_angle_deg, fwd) and player.global_position.y < 2.4:
				hit_player.emit(self, 1.0)
		Atk.SWEEP:
			_swing_fx(melee_aoe_radius * 1.05, sweep_half_angle_deg)
			shake.emit(0.35)
			# Waist height: a jump clears it.
			if _in_wedge(melee_aoe_radius * 1.05, sweep_half_angle_deg, fwd) and player.global_position.y < 0.9:
				hit_player.emit(self, 0.85)
		Atk.SLAM:
			shake.emit(1.0)
			Look.burst(get_parent(), global_position + fwd * 1.2 + Vector3(0.0, 0.3, 0.0), true)
			_frost_ring(global_position + fwd * 1.0, slam_aoe_radius, true)
			if _player_ok() and _flat_gap(global_position) <= slam_aoe_radius * 0.42 and player.global_position.y < 1.2:
				hit_player.emit(self, 1.2)

func _flat_gap(at: Vector3) -> float:
	if player == null or not is_instance_valid(player):
		return INF
	return Vector2(player.global_position.x - at.x, player.global_position.z - at.z).length()

func _in_wedge(radius: float, half_deg: float, fwd: Vector3) -> bool:
	if not _player_ok():
		return false
	var to := _flat_to_player()
	var d := to.length()
	if d > radius + 0.35:
		return false
	return d < 1.4 or to.normalized().dot(fwd) >= cos(deg_to_rad(half_deg))

## Frost fan left on the deck by a swing: the marked area flashes white-blue and ice spray flies along the arc.
func _swing_fx(radius: float, half_deg: float) -> void:
	var mat := _mark_mat.duplicate() as ShaderMaterial
	mat.set_shader_parameter("fill", 1.0)
	var fan := MeshInstance3D.new()
	fan.mesh = _mark.mesh
	fan.material_override = mat
	fan.top_level = true
	fan.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fan)
	fan.global_transform = _mark.global_transform
	fan.global_position = Vector3(global_position.x, 0.08, global_position.z)
	fan.scale = Vector3(radius, 1.0, radius)
	fan.global_rotation = Vector3(0.0, rotation.y, 0.0)
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("fill", v), 1.0, 0.0, 0.45)
	tw.tween_callback(fan.queue_free)
	var steps := 5 if half_deg < 90.0 else 9
	for i in steps:
		var a := rotation.y + deg_to_rad(lerpf(-half_deg, half_deg, float(i) / float(steps - 1)))
		var p := global_position + Vector3(sin(a), 0.0, cos(a)) * radius * 0.7 + Vector3(0.0, 0.4, 0.0)
		Look.burst(get_parent(), p, false)

## Expanding shockwave ring of snow; `harmful` rings hit a grounded player as they pass (jump or roll to clear them).
func _frost_ring(at: Vector3, reach: float, harmful: bool) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load(WAVE_SHADER)
	var cm := CylinderMesh.new()
	cm.top_radius = 1.04
	cm.bottom_radius = 1.0
	cm.height = 1.0
	cm.radial_segments = 72
	cm.cap_top = false
	cm.cap_bottom = false
	var ring := MeshInstance3D.new()
	ring.mesh = cm
	ring.material_override = mat
	ring.top_level = true
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	ring.global_position = Vector3(at.x, 0.45, at.z)
	_waves.append({"node": ring, "mat": mat, "r": 0.6, "reach": reach, "hit": not harmful})

func _update_waves(delta: float) -> void:
	for i in range(_waves.size() - 1, -1, -1):
		var w: Dictionary = _waves[i]
		var node: MeshInstance3D = w["node"]
		var reach := float(w["reach"])
		var r := float(w["r"]) + 11.0 * delta
		w["r"] = r
		node.scale = Vector3(r, 0.9, r)
		(w["mat"] as ShaderMaterial).set_shader_parameter("strength", clampf((reach - r) / 2.5, 0.0, 1.0))
		if not bool(w["hit"]) and alive and _player_ok() and absf(_flat_gap(node.global_position) - r) < 0.5:
			var grounded := player is CharacterBody3D and (player as CharacterBody3D).is_on_floor()
			if grounded or player.global_position.y < 0.35:
				w["hit"] = true
				hit_player.emit(self, 0.7)
		if r >= reach:
			node.queue_free()
			_waves.remove_at(i)

# ---------------------------------------------------------------- damage

func get_hit_center() -> Vector3:
	return global_position + Vector3(0.0, model_scale * (0.33 if state <= State.RISING else 0.5), 0.0)

func take_hit(damage: float) -> void:
	if not alive:
		return
	if dormant:
		# The ice seal turns the blade: a spray of frost and no damage.
		Look.burst(get_parent(), get_hit_center(), false)
		return
	hp = maxf(hp - damage, 0.0)
	hp_changed.emit(hp, max_hp)
	_flash()
	Look.burst(get_parent(), get_hit_center(), false)
	if hp <= 0.0:
		_die()

func _flash() -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.tween_method(func(v: float) -> void: _armor.set_shader_parameter("flash", v), 1.0, 0.0, 0.22)

func _die() -> void:
	alive = false
	state = State.DEAD
	remove_from_group("blade_target")
	_mark.visible = false
	_set_charge(0.0)
	for w: Dictionary in _waves:
		(w["node"] as Node).queue_free()
	_waves.clear()
	defeated.emit(self)
	_play(&"death", 1.0, 0.2)
	_sfx("roar", 0.0)
	# He freezes solid as he falls, then shatters.
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: _armor.set_shader_parameter("statue", v), 0.0, 1.0, 1.6)
	tw.parallel().tween_property(_eye_mat, "albedo_color", Color(0.1, 0.2, 0.3), 1.4)
	tw.tween_callback(_shatter)
	tw.tween_property(_holder, "scale", _holder.scale * 0.02, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(_halberd, "scale", Vector3.ONE * 0.02, 0.3)
	tw.tween_interval(1.2)
	tw.tween_callback(queue_free)

func _shatter() -> void:
	shake.emit(0.8)
	_sfx("crack", 3.0)
	var origin := global_position + Vector3(0.0, 1.0, 0.0)
	for i in 7:
		Look.burst(get_parent(), origin + Vector3(randf_range(-1.2, 1.2), randf_range(0.0, 1.6), randf_range(-1.2, 1.2)), true)
	var mat := Mats.ice({"glow": 0.6})
	for i in 26:
		var frag := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(randf_range(0.15, 0.5), randf_range(0.1, 0.35), randf_range(0.15, 0.5))
		frag.mesh = bm
		frag.material_override = mat
		frag.top_level = true
		add_child(frag)
		frag.global_position = origin
		frag.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		var v := Vector3(randf_range(-1.0, 1.0), randf_range(0.3, 1.2), randf_range(-1.0, 1.0)).normalized() * randf_range(2.5, 6.0)
		var land := origin + v * 0.7
		var ft := frag.create_tween()
		ft.tween_property(frag, "global_position", Vector3(land.x, maxf(origin.y + v.y * 0.4, 1.0), land.z), 0.35).set_ease(Tween.EASE_OUT)
		ft.tween_property(frag, "global_position:y", 0.12, 0.35).set_ease(Tween.EASE_IN)
		ft.tween_property(frag, "scale", Vector3.ZERO, 0.6).set_delay(0.9)
		ft.tween_callback(frag.queue_free)

## Called by the car after a player respawn so nothing is mid-swing.
func reset_to_idle() -> void:
	if alive and not dormant:
		_enter_pace()

# ---------------------------------------------------------------- sound

func _tone(f0: float, f1: float, dur: float, noise: float, grit: float = 0.0) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	var lp := 0.0
	for i in n:
		var u := float(i) / float(n)
		phase += TAU * lerpf(f0, f1, u) / rate
		var env := minf(u * 10.0, 1.0) * pow(1.0 - u, 0.6)
		lp = lerpf(lp, randf() - 0.5, 0.15)
		var growl := 1.0 + grit * sin(phase * 0.13) * sin(TAU * 31.0 * i / rate)
		var v := (sin(phase) * 0.55 * growl + sin(phase * 2.01) * 0.2 + lp * noise) * env
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w

func _make_sounds() -> void:
	if not _snd.is_empty():
		return
	_snd["charge"] = _tone(160.0, 420.0, 0.9, 0.6)
	_snd["hit"] = _tone(140.0, 40.0, 0.6, 2.2)
	_snd["roar"] = _tone(95.0, 62.0, 2.4, 1.6, 0.9)
	_snd["crack"] = _tone(900.0, 200.0, 0.5, 3.0)

func _sfx(key: String, db: float) -> void:
	if _voice == null or DisplayServer.get_name() == "headless" or not _snd.has(key):
		return
	_voice.stream = _snd[key]
	_voice.volume_db = db - 6.0 # mix pass 2026-12-14: 6 dB trim (roars clipped up close)
	_voice.play()
