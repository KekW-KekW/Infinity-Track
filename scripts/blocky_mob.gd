extends "res://scripts/car_enemy_base.gd"
## Blocky Car (blocky_car_1) mobs. All four are original, code-built voxel figures (no imported models or textures):
##   Kind.FARMHAND (enemy_blocky_villager) : Hamlet folk turned hostile. Square-jawed farmers in long work tunics with straw hats,
##                                          hoods or caps, a scowling brow and two amber eye slits; each carries a pitchfork (thrust)
##                                          or an axe, sickle or hoe (overhead chop). Clear wind-up, then the blow.
##   Kind.SENTINEL (enemy_blocky_golem)    : Slab Sentinel. A squat, broad guardian of pale chalk stone bound in iron bands, the head
##                                          sunk between heavy pauldrons with one amber visor slit, a rune core set in its chest and
##                                          fists that hang to its knees. Slow and very tough; raises both fists while a ring marks
##                                          the ground, then slams: shockwave damage and a hard knockback. Keeps to its post.
##   Kind.SHADE    (enemy_blocky_enderman) : Blink Shade. A tall cowled silhouette of near-black blocks with a single violet visor
##                                          band; no legs, a tail of shrinking blocks floating under it, long segmented arms with
##                                          claws, violet motes drifting off it. Blinks out and reappears beside you, rakes fast,
##                                          and often blinks away when cut. Untouchable while blinking.
##   Kind.MITE     (enemy_blocky_mite)     : Brick Mite. A small stone beetle with a three-plate shell, six legs and feelers that
##                                          scurries at you in a zigzag and bites, then skitters back.
## Movement follows the car's voxel world (blocky_voxels.gd: ground, body_free, prop_blocked; hall metres = car space / world_scale):
## a mob climbs at most STEP_UP, never walks off a drop deeper than MAX_DROP, never into water or a prop, and slides round corners.
## Mobs only notice Space Nomad on their own level. Each kill bursts chip_reward_min..max Data Chips (plus the usual potion roll).

enum Kind { FARMHAND, SENTINEL, SHADE, MITE }
enum State { IDLE, CHASE, WINDUP, STRIKE, RECOVER, STAGGER, RETURN, BLINK_OUT, BLINK_IN, BACKOFF, DEAD }

const STEP_UP := 0.6
const MAX_DROP := 1.25
const GRAVITY := 18.0
const EMBER := Color(2.4, 1.15, 0.3)
const VIOLET := Color(1.7, 0.45, 2.6)
const RUNE_TEAL := Color(0.3, 2.0, 1.7)
const BoxBatch := preload("res://scripts/blocky_box_batch.gd")

## Pushed in by the car before add_child.
var kind: int = Kind.FARMHAND
var move_speed: float = 2.3
var aggro_range: float = 10.0
var strike_range: float = 1.7
var telegraph_time: float = 0.75
## Orange/yellow slam floor circle under the golem's attack. Off = only the physical animation shows.
@export var show_slam_floor_ring: bool = false
var recover_time: float = 0.9
var chip_reward_min: int = 1
var chip_reward_max: int = 3
## blocky_voxels.gd instance (hall-local queries) and the hall's scale (car space = hall * world_scale).
var world: RefCounted
var world_scale: float = 1.0
## Post (car space). Sentinels walk back to it; the others idle around it.
var home: Vector3 = Vector3.ZERO
var leash_range: float = 0.0
## Look variant (hat / tool / coat colours).
var variant: int = 0
## Sentinel slam.
var slam_radius: float = 3.0
var knockback: float = 0.0
## Shade blink.
var teleport_cooldown: float = 3.5

var state: int = State.IDLE
var _radius: float = 0.34
var _target_y: float = 0.0
var _vy: float = 0.0
var _detour_sign: float = 1.0
var _detour_t: float = 0.0
var _phase: float = 0.0
var _moving: float = 0.0
var _struck: bool = false
var _hits_taken: int = 0
var _stagger_cd: float = 0.0
var _blink_cd: float = 0.0
var _blink_to: Vector3 = Vector3.ZERO
var _blink_then_strike: bool = false
var _bite_cd: float = 0.0
var _idle_goal: Vector3 = Vector3.ZERO
var _idle_t: float = 0.0
var _home_yaw: float = 0.0
var _lean: float = 0.0

# figure parts
var _fig: Node3D
var _torso: Node3D
var _head: Node3D
var _legs: Array[Node3D] = []
var _arms: Array[Node3D] = []
var _elbows: Array[Node3D] = []
var _tool: Node3D
var _thrust: bool = false
var _tail: Array[Node3D] = []
var _mite_legs: Array[Node3D] = []
var _feelers: Array[Node3D] = []
var _glow_mats: Array[StandardMaterial3D] = []
var _glow_base: Array[float] = []
var _ring_outer: MeshInstance3D
var _ring_inner: MeshInstance3D
var _ring_mat_o: StandardMaterial3D
var _ring_mat_i: StandardMaterial3D
var _motes: CPUParticles3D

static var _ptex: Dictionary = {}
## Boxes waiting to be merged, per moving part (Node3D -> Array of [size, Transform3D, Color]); see _bake().
var _pending: Dictionary = {}
var _body_mat: StandardMaterial3D

# ---------------------------------------------------------------- setup

func _ready() -> void:
	var s := world_scale
	match kind:
		Kind.FARMHAND:
			_radius = 0.32 * s
			_hit_offset = Vector3(0.0, 1.05 * s, 0.0)
			spark_color = Color(2.2, 1.6, 0.6)
			body_radius = 0.34 * s
			body_height = 1.85 * s
		Kind.SENTINEL:
			_radius = 0.62 * s
			_hit_offset = Vector3(0.0, 1.45 * s, 0.0)
			spark_color = Color(1.9, 1.9, 1.7)
			body_radius = 0.85 * s
			body_height = 2.6 * s
		Kind.SHADE:
			_radius = 0.3 * s
			_hit_offset = Vector3(0.0, 1.45 * s, 0.0)
			spark_color = Color(1.8, 0.6, 2.6)
			body_radius = 0.32 * s
			body_height = 2.5 * s
		Kind.MITE:
			_radius = 0.24 * s
			_hit_offset = Vector3(0.0, 0.28 * s, 0.0)
			spark_color = Color(2.4, 1.2, 0.5)
			body_radius = 0.3 * s
			body_height = 0.45 * s
	_time = randf() * 6.0
	_phase = randf() * TAU
	_home_yaw = rotation.y
	_target_y = position.y
	if home == Vector3.ZERO:
		home = position
	_idle_goal = position
	_idle_t = randf_range(1.0, 4.0)
	super._ready()

func _build_placeholder() -> void:
	_fig = Node3D.new()
	_fig.scale = Vector3.ONE * world_scale
	_rig.add_child(_fig)
	match kind:
		Kind.FARMHAND:
			_build_farmhand()
		Kind.SENTINEL:
			_build_sentinel()
		Kind.SHADE:
			_build_shade()
		Kind.MITE:
			_build_mite()
	_bake()

## Merges each moving part's plain boxes into one mesh (vertex colours, one pixel-textured material per mob that also takes the hit
## flash), so a mob costs a handful of draw calls. Glowing parts (eyes, visor, rune core, seams) stay separate meshes.
func _bake() -> void:
	var tex_kind: String = ["cloth", "stone", "void", "stone"][kind]
	_body_mat = _mat(Color(1, 1, 1), 0.85, 0.0)
	_body_mat.vertex_color_use_as_albedo = true
	_body_mat.vertex_color_is_srgb = true
	_body_mat.albedo_texture = _pixel_tex(tex_kind)
	_body_mat.uv1_triplanar = true
	_body_mat.uv1_scale = Vector3.ONE * 1.5
	_body_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	for part in _pending:
		var list: Array = _pending[part]
		var b := BoxBatch.new()
		for e in list:
			b.add(e[0], e[1], e[2])
		var mi := MeshInstance3D.new()
		mi.mesh = b.commit(_body_mat)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(part as Node3D).add_child(mi)
	_pending.clear()

## Small nearest-filtered pixel textures (shared), multiplied by each part's colour so the figures read as voxel art.
static func _pixel_tex(kind_name: String) -> ImageTexture:
	if _ptex.has(kind_name):
		return _ptex[kind_name]
	var img := Image.create_empty(16, 16, false, Image.FORMAT_RGB8)
	for y in 16:
		for x in 16:
			var h := ((x * 73856093) ^ (y * 19349663) ^ (kind_name.length() * 83492791)) & 0xffff
			var n := float(h % 1000) / 1000.0
			var c := (((x >> 2) * 31 + (y >> 2) * 17 + kind_name.length() * 7) % 11) / 10.0
			var val := 1.0
			match kind_name:
				"cloth":
					val = 0.9 + 0.06 * float((x + y) % 2) + (n - 0.5) * 0.1
					if y % 4 == 0:
						val -= 0.05
				"stone":
					val = 0.86 + (c - 0.5) * 0.18 + (n - 0.5) * 0.1
					if n > 0.95:
						val -= 0.25
				"skin":
					val = 0.95 + (n - 0.5) * 0.08
				"wood":
					val = 0.85 + 0.08 * sin(float(x) * 1.7 + float(y % 5) * 0.2) + (n - 0.5) * 0.08
					if x % 5 == 0:
						val -= 0.08
				"metal":
					val = 0.85 + (n - 0.5) * 0.1 + (0.12 if y == 2 else 0.0)
				"void":
					val = 0.8 + (n - 0.5) * 0.3
			val = clampf(val, 0.0, 1.0)
			img.set_pixel(x, y, Color(val, val, val))
	var t := ImageTexture.create_from_image(img)
	_ptex[kind_name] = t
	return t

## Part colour. Plain parts are merged into the mob's one body mesh (_bake), so this only carries the colour.
func _pm(col: Color, _tex_kind: String = "", _rough: float = 0.85, _metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	return m

## Emissive eye / rune material whose glow the state machine drives.
func _glow_mat(col: Color, energy: float) -> StandardMaterial3D:
	var m := _mat(col * 0.4, 0.4, 0.0, col, energy)
	_glow_mats.append(m)
	_glow_base.append(energy)
	return m

func _glow(f: float) -> void:
	for i in _glow_mats.size():
		var m := _glow_mats[i]
		if m != null and (_flash_tween == null or not _flash_tween.is_valid()):
			m.emission_energy_multiplier = _glow_base[i] * (1.0 + f * 2.2)

func _pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n

## A box on a moving part: glowing parts become their own mesh, plain ones wait for _bake().
func _bx(parent: Node3D, size: Vector3, mat: StandardMaterial3D, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> void:
	if _glow_mats.has(mat):
		var mi := _box(parent, size, mat, pos)
		mi.rotation = rot
		return
	if not _pending.has(parent):
		_pending[parent] = []
	(_pending[parent] as Array).append([size, Transform3D(Basis.from_euler(rot), pos), mat.albedo_color])

# ---------------------------------------------------------------- Hamlet farmhand

func _build_farmhand() -> void:
	var coats := [Color(0.5, 0.26, 0.16), Color(0.36, 0.4, 0.22), Color(0.27, 0.33, 0.42), Color(0.6, 0.53, 0.4), Color(0.42, 0.2, 0.22)]
	var hairs := [Color(0.22, 0.14, 0.08), Color(0.5, 0.42, 0.3), Color(0.12, 0.1, 0.09), Color(0.62, 0.32, 0.14)]
	var skins := [Color(0.78, 0.6, 0.46), Color(0.6, 0.43, 0.3), Color(0.86, 0.7, 0.56), Color(0.47, 0.32, 0.22)]
	var coat := _pm(coats[variant % coats.size()], "cloth")
	var coat_dark := _pm((coats[(variant + 2) % coats.size()] as Color).darkened(0.35), "cloth")
	var skin := _pm(skins[(variant * 3 + 1) % skins.size()], "skin", 0.7)
	var hair := _pm(hairs[(variant + 1) % hairs.size()], "cloth")
	var leather := _pm(Color(0.3, 0.19, 0.11), "wood", 0.75)
	var boot := _pm(Color(0.16, 0.11, 0.08), "wood", 0.8)
	var dark := _pm(Color(0.08, 0.06, 0.05), "skin", 0.9)
	var eye := _glow_mat(EMBER, 1.4)
	# Legs (hip pivots) under a knee-length tunic.
	for sx in [-1.0, 1.0]:
		var hip := _pivot(_fig, Vector3(0.13 * sx, 0.78, 0.0))
		_bx(hip, Vector3(0.22, 0.62, 0.24), coat_dark, Vector3(0.0, -0.31, 0.0))
		_bx(hip, Vector3(0.26, 0.18, 0.33), boot, Vector3(0.0, -0.69, 0.035))
		_legs.append(hip)
	_torso = _pivot(_fig, Vector3(0.0, 0.78, 0.0))
	_bx(_torso, Vector3(0.58, 0.36, 0.36), coat, Vector3(0.0, -0.06, 0.0)) # tunic skirt
	_bx(_torso, Vector3(0.56, 0.6, 0.32), coat, Vector3(0.0, 0.4, 0.0))
	_bx(_torso, Vector3(0.6, 0.08, 0.36), leather, Vector3(0.0, 0.1, 0.0)) # belt
	_bx(_torso, Vector3(0.1, 0.08, 0.04), _pm(Color(0.55, 0.5, 0.36), "metal", 0.4, 0.6), Vector3(0.0, 0.1, 0.185))
	_bx(_torso, Vector3(0.48, 0.1, 0.34), coat_dark, Vector3(0.0, 0.66, 0.0)) # collar / shoulders
	if variant % 2 == 0:
		_bx(_torso, Vector3(0.4, 0.62, 0.03), leather, Vector3(0.0, 0.2, 0.18)) # work apron
	# Arms (shoulder pivots); the right hand holds the tool.
	for sx in [-1.0, 1.0]:
		var sh := _pivot(_torso, Vector3(0.37 * sx, 0.62, 0.0))
		_bx(sh, Vector3(0.18, 0.36, 0.2), coat, Vector3(0.0, -0.14, 0.0))
		_bx(sh, Vector3(0.17, 0.3, 0.19), coat_dark, Vector3(0.0, -0.45, 0.0))
		_bx(sh, Vector3(0.16, 0.14, 0.17), skin, Vector3(0.0, -0.66, 0.0))
		_arms.append(sh)
	# Head: square jaw, scowling brows, amber eye slits.
	_head = _pivot(_torso, Vector3(0.0, 0.72, 0.0))
	_bx(_head, Vector3(0.4, 0.4, 0.38), skin, Vector3(0.0, 0.2, 0.0))
	_bx(_head, Vector3(0.1, 0.04, 0.02), eye, Vector3(-0.09, 0.23, 0.195))
	_bx(_head, Vector3(0.1, 0.04, 0.02), eye, Vector3(0.09, 0.23, 0.195))
	_bx(_head, Vector3(0.15, 0.05, 0.04), hair, Vector3(-0.09, 0.285, 0.19), Vector3(0.0, 0.0, -0.3))
	_bx(_head, Vector3(0.15, 0.05, 0.04), hair, Vector3(0.09, 0.285, 0.19), Vector3(0.0, 0.0, 0.3))
	_bx(_head, Vector3(0.14, 0.025, 0.02), dark, Vector3(0.0, 0.11, 0.195))
	match variant % 4:
		0: # straw hat
			var straw := _pm(Color(0.82, 0.68, 0.36), "wood", 0.9)
			_bx(_head, Vector3(0.64, 0.04, 0.62), straw, Vector3(0.0, 0.43, 0.0))
			_bx(_head, Vector3(0.36, 0.17, 0.34), straw, Vector3(0.0, 0.53, 0.0))
			_bx(_head, Vector3(0.37, 0.05, 0.35), _pm(Color(0.5, 0.16, 0.12), "cloth"), Vector3(0.0, 0.47, 0.0))
			_bx(_head, Vector3(0.42, 0.12, 0.06), hair, Vector3(0.0, 0.34, -0.17))
		1: # hood
			var hood := _pm((coats[(variant + 3) % coats.size()] as Color).darkened(0.2), "cloth")
			_bx(_head, Vector3(0.48, 0.08, 0.44), hood, Vector3(0.0, 0.44, -0.02))
			_bx(_head, Vector3(0.48, 0.46, 0.07), hood, Vector3(0.0, 0.22, -0.215))
			_bx(_head, Vector3(0.06, 0.44, 0.42), hood, Vector3(-0.235, 0.22, -0.01))
			_bx(_head, Vector3(0.06, 0.44, 0.42), hood, Vector3(0.235, 0.22, -0.01))
			_bx(_head, Vector3(0.48, 0.14, 0.2), hood, Vector3(0.0, -0.02, -0.12)) # cowl at the neck
		2: # flat cap
			var cap := _pm(Color(0.25, 0.24, 0.22), "cloth")
			_bx(_head, Vector3(0.43, 0.11, 0.41), cap, Vector3(0.0, 0.45, -0.01))
			_bx(_head, Vector3(0.36, 0.03, 0.15), cap, Vector3(0.0, 0.41, 0.26))
			_bx(_head, Vector3(0.42, 0.1, 0.06), hair, Vector3(0.0, 0.33, -0.17))
		_: # bare, braided headband and a beard
			_bx(_head, Vector3(0.42, 0.1, 0.4), hair, Vector3(0.0, 0.43, -0.01))
			_bx(_head, Vector3(0.42, 0.05, 0.4), _pm(Color(0.5, 0.16, 0.12), "cloth"), Vector3(0.0, 0.37, 0.0))
	if variant % 3 == 1:
		_bx(_head, Vector3(0.34, 0.15, 0.07), hair, Vector3(0.0, 0.07, 0.19)) # beard
	_build_tool(leather)

## The farm tool in the right fist, shaft across the grip (the car of each farmhand picks it from `variant`).
func _build_tool(handle_mat: StandardMaterial3D) -> void:
	var iron := _pm(Color(0.42, 0.43, 0.45), "metal", 0.45, 0.75)
	var wood := _pm(Color(0.46, 0.32, 0.18), "wood", 0.8)
	_tool = _pivot(_arms[0], Vector3(0.0, -0.66, 0.0))
	match variant % 4:
		0: # pitchfork: thrust
			_thrust = true
			_bx(_tool, Vector3(0.05, 0.05, 1.62), wood, Vector3(0.0, 0.0, 0.26))
			_bx(_tool, Vector3(0.34, 0.05, 0.05), iron, Vector3(0.0, 0.0, 1.06))
			for tx in [-0.15, 0.0, 0.15]:
				_bx(_tool, Vector3(0.035, 0.035, 0.32), iron, Vector3(tx, 0.0, 1.24))
		1: # axe
			_bx(_tool, Vector3(0.06, 0.06, 0.86), wood, Vector3(0.0, 0.0, 0.24))
			_bx(_tool, Vector3(0.05, 0.26, 0.2), iron, Vector3(0.0, -0.12, 0.6))
			_bx(_tool, Vector3(0.06, 0.08, 0.12), iron, Vector3(0.0, 0.05, 0.6))
			_bx(_tool, Vector3(0.055, 0.05, 0.22), _pm(Color(0.75, 0.75, 0.78), "metal", 0.3, 0.8), Vector3(0.0, -0.255, 0.6))
		2: # sickle
			_bx(_tool, Vector3(0.06, 0.06, 0.32), handle_mat, Vector3(0.0, 0.0, 0.1))
			var curve := [Vector3(0.0, -0.02, 0.3), Vector3(0.0, -0.1, 0.4), Vector3(0.0, -0.21, 0.44), Vector3(0.0, -0.32, 0.42), Vector3(0.0, -0.4, 0.35)]
			for i in curve.size():
				_bx(_tool, Vector3(0.025, 0.12, 0.07), iron, curve[i], Vector3(0.5 + i * 0.45, 0.0, 0.0))
		_: # hoe
			_bx(_tool, Vector3(0.05, 0.05, 1.3), wood, Vector3(0.0, 0.0, 0.32))
			_bx(_tool, Vector3(0.22, 0.18, 0.04), iron, Vector3(0.0, -0.08, 0.95))
			_bx(_tool, Vector3(0.05, 0.06, 0.08), iron, Vector3(0.0, 0.02, 0.95))

# ---------------------------------------------------------------- Slab Sentinel

func _build_sentinel() -> void:
	var chalk := _pm(Color(0.8, 0.79, 0.74), "stone", 0.95)
	var chalk_d := _pm(Color(0.62, 0.61, 0.57), "stone", 0.95)
	var iron := _pm(Color(0.22, 0.23, 0.25), "metal", 0.5, 0.7)
	var moss := _pm(Color(0.25, 0.42, 0.16), "cloth", 1.0)
	var crack := _pm(Color(0.2, 0.19, 0.18), "stone", 1.0)
	var visor := _glow_mat(EMBER, 1.8)
	var core := _glow_mat(RUNE_TEAL, 1.6)
	for sx in [-1.0, 1.0]:
		var hip := _pivot(_fig, Vector3(0.36 * sx, 0.84, 0.0))
		_bx(hip, Vector3(0.5, 0.66, 0.54), chalk_d, Vector3(0.0, -0.3, 0.0))
		_bx(hip, Vector3(0.54, 0.08, 0.58), iron, Vector3(0.0, -0.42, 0.0))
		_bx(hip, Vector3(0.6, 0.2, 0.72), chalk_d, Vector3(0.0, -0.74, 0.07))
		_legs.append(hip)
	_bx(_fig, Vector3(1.0, 0.3, 0.66), chalk_d, Vector3(0.0, 0.97, 0.0))
	_torso = _pivot(_fig, Vector3(0.0, 1.08, 0.0))
	_bx(_torso, Vector3(1.48, 1.05, 0.94), chalk, Vector3(0.0, 0.56, 0.0))
	_bx(_torso, Vector3(1.6, 0.34, 1.02), chalk, Vector3(0.0, 1.0, 0.02)) # chest shelf
	_bx(_torso, Vector3(1.53, 0.09, 0.99), iron, Vector3(0.0, 0.18, 0.0))
	_bx(_torso, Vector3(1.53, 0.09, 0.99), iron, Vector3(0.0, 0.8, 0.0))
	for rx in [-0.6, -0.2, 0.2, 0.6]:
		_bx(_torso, Vector3(0.06, 0.06, 0.03), iron, Vector3(rx, 0.18, 0.5))
	# Rune core: a diamond set in an iron frame.
	_bx(_torso, Vector3(0.5, 0.5, 0.05), iron, Vector3(0.0, 0.52, 0.47))
	_bx(_torso, Vector3(0.28, 0.28, 0.06), core, Vector3(0.0, 0.52, 0.49), Vector3(0.0, 0.0, PI * 0.25))
	# Cracks and moss.
	_bx(_torso, Vector3(0.03, 0.34, 0.02), crack, Vector3(-0.45, 0.48, 0.475), Vector3(0.0, 0.0, 0.35))
	_bx(_torso, Vector3(0.03, 0.22, 0.02), crack, Vector3(-0.38, 0.28, 0.475), Vector3(0.0, 0.0, -0.4))
	_bx(_torso, Vector3(0.03, 0.26, 0.02), crack, Vector3(0.52, 0.66, 0.475), Vector3(0.0, 0.0, -0.25))
	_bx(_torso, Vector3(0.7, 0.07, 0.5), moss, Vector3(-0.3, 1.2, -0.15))
	# Head sunk low between the shoulders, one visor slit.
	_head = _pivot(_torso, Vector3(0.0, 1.06, 0.2))
	_bx(_head, Vector3(0.64, 0.46, 0.56), chalk, Vector3(0.0, 0.14, 0.0))
	_bx(_head, Vector3(0.7, 0.1, 0.14), chalk_d, Vector3(0.0, 0.31, 0.24))
	_bx(_head, Vector3(0.46, 0.07, 0.03), visor, Vector3(0.0, 0.2, 0.285))
	_bx(_head, Vector3(0.52, 0.14, 0.1), iron, Vector3(0.0, 0.0, 0.25))
	_bx(_head, Vector3(0.3, 0.05, 0.3), moss, Vector3(0.12, 0.39, -0.05))
	# Pauldrons and arms; fists hang to the knees.
	for sx in [-1.0, 1.0]:
		_bx(_torso, Vector3(0.56, 0.4, 0.82), chalk_d, Vector3(0.93 * sx, 1.08, 0.0), Vector3(0.0, 0.0, -0.22 * sx))
		_bx(_torso, Vector3(0.58, 0.07, 0.84), iron, Vector3(0.93 * sx, 0.9, 0.0), Vector3(0.0, 0.0, -0.22 * sx))
		var sh := _pivot(_torso, Vector3(0.98 * sx, 0.92, 0.0))
		_bx(sh, Vector3(0.42, 0.56, 0.46), chalk, Vector3(0.0, -0.3, 0.0))
		var el := _pivot(sh, Vector3(0.0, -0.58, 0.0))
		_bx(el, Vector3(0.54, 0.66, 0.54), chalk, Vector3(0.0, -0.33, 0.0))
		_bx(el, Vector3(0.57, 0.08, 0.57), iron, Vector3(0.0, -0.18, 0.0))
		_bx(el, Vector3(0.68, 0.56, 0.7), chalk_d, Vector3(0.0, -0.9, 0.02))
		_bx(el, Vector3(0.7, 0.07, 0.72), iron, Vector3(0.0, -0.66, 0.02))
		_arms.append(sh)
		_elbows.append(el)
	if variant % 2 == 1:
		_bx(_torso, Vector3(0.3, 0.06, 0.4), moss, Vector3(1.0, 1.3, 0.1))
	_build_slam_ring()

func _build_slam_ring() -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.02
	disc.radial_segments = 32
	_ring_mat_o = StandardMaterial3D.new()
	_ring_mat_o.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat_o.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat_o.albedo_color = Color(1.0, 0.55, 0.15, 0.0)
	_ring_mat_o.no_depth_test = false
	_ring_mat_i = _ring_mat_o.duplicate() as StandardMaterial3D
	_ring_outer = MeshInstance3D.new()
	_ring_outer.mesh = disc
	_ring_outer.material_override = _ring_mat_o
	_ring_outer.top_level = true
	_ring_outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring_outer.visible = false
	add_child(_ring_outer)
	_ring_inner = MeshInstance3D.new()
	_ring_inner.mesh = disc
	_ring_inner.material_override = _ring_mat_i
	_ring_inner.top_level = true
	_ring_inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring_inner.visible = false
	add_child(_ring_inner)

# ---------------------------------------------------------------- Blink Shade

func _build_shade() -> void:
	var body := _pm(Color(0.05, 0.045, 0.06), "void", 0.9)
	var body2 := _pm(Color(0.085, 0.07, 0.1), "void", 0.85)
	var seam := _glow_mat(VIOLET, 0.6)
	var visor := _glow_mat(VIOLET, 2.2)
	_torso = _pivot(_fig, Vector3(0.0, 0.35, 0.0))
	# Floating tail of shrinking blocks.
	var widths := [0.36, 0.27, 0.19, 0.11]
	for i in widths.size():
		var w: float = widths[i]
		var seg := _pivot(_torso, Vector3(0.0, 0.42 - i * 0.2, 0.0))
		_bx(seg, Vector3(w, 0.2, w * 0.8), body if i % 2 == 0 else body2, Vector3.ZERO)
		_tail.append(seg)
	_bx(_torso, Vector3(0.48, 0.9, 0.3), body, Vector3(0.0, 0.98, 0.0))
	for k in 3:
		_bx(_torso, Vector3(0.26 - k * 0.05, 0.03, 0.01), seam, Vector3(0.0, 1.22 - k * 0.16, 0.155))
	_bx(_torso, Vector3(0.8, 0.14, 0.3), body2, Vector3(0.0, 1.45, 0.0))
	_bx(_torso, Vector3(0.14, 0.12, 0.14), body, Vector3(0.0, 1.57, 0.0))
	# Cowled head, a single visor band.
	_head = _pivot(_torso, Vector3(0.0, 1.6, 0.0))
	_bx(_head, Vector3(0.36, 0.62, 0.4), body, Vector3(0.0, 0.31, 0.0))
	_bx(_head, Vector3(0.44, 0.07, 0.07), body2, Vector3(0.0, 0.63, 0.19))
	_bx(_head, Vector3(0.06, 0.6, 0.07), body2, Vector3(-0.2, 0.33, 0.19))
	_bx(_head, Vector3(0.06, 0.6, 0.07), body2, Vector3(0.2, 0.33, 0.19))
	_bx(_head, Vector3(0.44, 0.5, 0.08), body2, Vector3(0.0, 0.34, -0.19))
	_bx(_head, Vector3(0.3, 0.06, 0.02), visor, Vector3(0.0, 0.4, 0.205))
	# Long segmented arms with claws.
	for sx in [-1.0, 1.0]:
		var sh := _pivot(_torso, Vector3(0.43 * sx, 1.42, 0.0))
		_bx(sh, Vector3(0.11, 0.44, 0.11), body2, Vector3(0.0, -0.22, 0.0))
		var el := _pivot(sh, Vector3(0.0, -0.46, 0.0))
		_bx(el, Vector3(0.1, 0.48, 0.1), body, Vector3(0.0, -0.24, 0.0))
		_bx(el, Vector3(0.14, 0.1, 0.13), body2, Vector3(0.0, -0.52, 0.0))
		for cx in [-0.045, 0.0, 0.045]:
			_bx(el, Vector3(0.028, 0.24, 0.028), body, Vector3(cx, -0.66, 0.04), Vector3(0.35, 0.0, 0.0))
		_bx(el, Vector3(0.11, 0.02, 0.01), seam, Vector3(0.0, -0.1, 0.055))
		_arms.append(sh)
		_elbows.append(el)
	_motes = CPUParticles3D.new()
	_motes.amount = 12
	_motes.lifetime = 1.6
	_motes.local_coords = false
	_motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_motes.emission_box_extents = Vector3(0.35, 0.9, 0.25) * world_scale
	_motes.direction = Vector3.UP
	_motes.spread = 25.0
	_motes.gravity = Vector3.ZERO
	_motes.initial_velocity_min = 0.15
	_motes.initial_velocity_max = 0.45
	_motes.scale_amount_min = 0.6
	_motes.scale_amount_max = 1.2
	var mb := BoxMesh.new()
	mb.size = Vector3.ONE * 0.05 * world_scale
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.albedo_color = Color(1.4, 0.45, 2.2)
	mb.material = mm
	_motes.mesh = mb
	_motes.position = Vector3(0.0, 1.3 * world_scale, 0.0)
	_rig.add_child(_motes)

# ---------------------------------------------------------------- Brick Mite

func _build_mite() -> void:
	var shell := _pm(Color(0.66, 0.6, 0.54), "stone", 0.9)
	var shell_d := _pm(Color(0.5, 0.45, 0.4), "stone", 0.9)
	var under := _pm(Color(0.27, 0.23, 0.2), "stone", 0.95)
	var eye := _glow_mat(Color(2.6, 0.9, 0.2), 1.6)
	_torso = _pivot(_fig, Vector3(0.0, 0.0, 0.0))
	_bx(_torso, Vector3(0.34, 0.12, 0.62), under, Vector3(0.0, 0.11, 0.0))
	_bx(_torso, Vector3(0.36, 0.18, 0.22), shell, Vector3(0.0, 0.2, -0.2))
	_bx(_torso, Vector3(0.42, 0.22, 0.24), shell_d, Vector3(0.0, 0.22, 0.02))
	_bx(_torso, Vector3(0.38, 0.04, 0.25), shell, Vector3(0.0, 0.34, 0.02))
	_bx(_torso, Vector3(0.26, 0.04, 0.2), shell_d, Vector3(0.0, 0.3, -0.2))
	_head = _pivot(_torso, Vector3(0.0, 0.16, 0.2))
	_bx(_head, Vector3(0.28, 0.16, 0.16), shell, Vector3(0.0, 0.0, 0.06))
	_bx(_head, Vector3(0.05, 0.04, 0.02), eye, Vector3(-0.07, 0.03, 0.145))
	_bx(_head, Vector3(0.05, 0.04, 0.02), eye, Vector3(0.07, 0.03, 0.145))
	for sx in [-1.0, 1.0]:
		_bx(_head, Vector3(0.04, 0.04, 0.12), under, Vector3(0.06 * sx, -0.06, 0.18), Vector3(0.0, -0.4 * sx, 0.0))
		var fe := _pivot(_head, Vector3(0.08 * sx, 0.06, 0.12))
		_bx(fe, Vector3(0.02, 0.02, 0.22), under, Vector3(0.0, 0.0, 0.11))
		fe.rotation = Vector3(-0.5, 0.35 * sx, 0.0)
		_feelers.append(fe)
		for i in 3:
			var lg := _pivot(_torso, Vector3(0.17 * sx, 0.12, -0.18 + i * 0.18))
			_bx(lg, Vector3(0.2, 0.04, 0.04), under, Vector3(0.1 * sx, -0.03, 0.0), Vector3(0.0, 0.0, -0.5 * sx))
			_bx(lg, Vector3(0.04, 0.12, 0.04), under, Vector3(0.19 * sx, -0.1, 0.0))
			_mite_legs.append(lg)

# ---------------------------------------------------------------- world queries (car space)

func _ground_at(p: Vector3, feet: float) -> float:
	var s := world_scale
	if world == null:
		return feet
	var g: float = world.call("ground", p.x / s, p.z / s, feet / s, STEP_UP)
	if g < -1.0e8:
		return -INF
	return g * s

## Car-space ground at p when this mob may stand there coming from feet height `feet`; NAN when it may not.
func _spot_ok(p: Vector3, feet: float) -> float:
	if world == null:
		return feet
	var s := world_scale
	var g := _ground_at(p, feet)
	if g == -INF or g < feet - MAX_DROP * s:
		return NAN
	var hx := p.x / s
	var hz := p.z / s
	var gf := g / s
	if not bool(world.call("body_free", hx, hz, gf)) or bool(world.call("prop_blocked", hx, hz, gf)):
		return NAN
	var r := _radius / s
	for o in [Vector2(r, 0.0), Vector2(-r, 0.0), Vector2(0.0, r), Vector2(0.0, -r)]:
		var q: Vector2 = o
		if not bool(world.call("body_free", hx + q.x, hz + q.y, gf)) or bool(world.call("prop_blocked", hx + q.x, hz + q.y, gf)):
			return NAN
	return g

## Steps toward dir (flat), sliding round obstacles. True when it moved.
func _walk(dir: Vector3, speed: float, delta: float) -> bool:
	dir.y = 0.0
	if dir.length_squared() < 0.0001:
		return false
	dir = dir.normalized()
	var step := speed * delta
	for a in [0.0, 0.55, -0.55, 1.1, -1.1, 1.65, -1.65]:
		var ang: float = a * _detour_sign
		var d := dir.rotated(Vector3.UP, ang)
		var np := position + d * step
		var g := _spot_ok(np, _target_y)
		if not is_nan(g):
			position.x = np.x
			position.z = np.z
			_target_y = g
			if a != 0.0:
				_detour_t = 0.9
			_moving = 1.0
			return true
	_detour_sign = -_detour_sign
	return false

func _settle_y(delta: float) -> void:
	if position.y > _target_y + 0.02:
		_vy -= GRAVITY * world_scale * delta
		position.y = maxf(position.y + _vy * delta, _target_y)
	else:
		_vy = 0.0
		position.y = move_toward(position.y, _target_y, 4.0 * world_scale * delta)

func _same_level(max_dy: float) -> bool:
	return absf(_player_pos().y - _target_y) < max_dy * world_scale

func _can_see_player() -> bool:
	if not _targetable():
		return false
	var dy := 4.2 if kind == Kind.SHADE else 2.2
	return _same_level(dy) and _flat_to_player().length() < aggro_range

# ---------------------------------------------------------------- update

func _update_enemy(delta: float) -> void:
	_stagger_cd = maxf(_stagger_cd - delta, 0.0)
	_blink_cd = maxf(_blink_cd - delta, 0.0)
	_bite_cd = maxf(_bite_cd - delta, 0.0)
	_detour_t -= delta
	if _detour_t <= 0.0 and randf() < delta * 0.5:
		_detour_sign = 1.0 if randf() < 0.5 else -1.0
	_moving = maxf(_moving - delta * 4.0, 0.0)
	match kind:
		Kind.FARMHAND:
			_farmhand(delta)
		Kind.SENTINEL:
			_sentinel(delta)
		Kind.SHADE:
			_shade(delta)
		Kind.MITE:
			_mite(delta)
	_settle_y(delta)
	_animate(delta)

func _idle_roam(delta: float, radius: float, speed: float) -> void:
	_idle_t -= delta
	if _idle_t <= 0.0:
		_idle_t = randf_range(2.5, 6.0)
		var a := randf() * TAU
		_idle_goal = home + Vector3(cos(a), 0.0, sin(a)) * randf_range(0.0, radius)
	var to := _idle_goal - position
	to.y = 0.0
	if to.length() > 0.25:
		if _walk(to, speed, delta):
			_face(to, 3.0, delta)
		else:
			_idle_goal = position

func _go_chase() -> void:
	state = State.CHASE
	_t = 0.0

func _farmhand(delta: float) -> void:
	var to_p := _flat_to_player()
	var dist := to_p.length()
	match state:
		State.IDLE:
			_idle_roam(delta, 1.8 * world_scale, 0.7 * world_scale)
			if _can_see_player():
				_go_chase()
		State.CHASE:
			if not _targetable() or not _same_level(2.2) or dist > aggro_range * 1.8:
				state = State.IDLE
				home = position
				return
			_face(to_p, 5.0, delta)
			if dist > strike_range * 0.75:
				_walk(to_p, move_speed, delta)
			if dist <= strike_range and _t > 0.3:
				state = State.WINDUP
				_t = 0.0
				_struck = false
		State.WINDUP:
			_face(to_p, 3.0, delta)
			_glow(clampf(_t / telegraph_time, 0.0, 1.0))
			if _t >= telegraph_time:
				state = State.STRIKE
				_t = 0.0
		State.STRIKE:
			if _thrust:
				var fwd := Vector3(sin(rotation.y), 0.0, cos(rotation.y))
				_walk(fwd, 2.2 * world_scale, delta)
			if not _struck and _t >= 0.08:
				_struck = true
				_try_hit(strike_range + 0.35 * world_scale, 0.3)
			if _t >= 0.22:
				state = State.RECOVER
				_t = 0.0
				_glow(0.0)
		State.RECOVER:
			if _t >= recover_time:
				_go_chase()
		State.STAGGER:
			if _t < 0.18:
				_walk(-Vector3(sin(rotation.y), 0.0, cos(rotation.y)), 2.0 * world_scale, delta)
			if _t >= 0.5:
				_go_chase()

func _try_hit(reach: float, cone: float) -> void:
	if not _targetable():
		return
	var to_p := _flat_to_player()
	var d := to_p.length()
	var fwd := Vector3(sin(rotation.y), 0.0, cos(rotation.y))
	if d <= reach and (d < 0.8 * world_scale or to_p.normalized().dot(fwd) > cone) and absf(_player_pos().y - global_position.y) < 1.6 * world_scale:
		hit_player.emit(self)

func _sentinel(delta: float) -> void:
	var to_p := _flat_to_player()
	var dist := to_p.length()
	var from_home := position - home
	from_home.y = 0.0
	match state:
		State.IDLE:
			rotation.y = lerp_angle(rotation.y, _home_yaw + sin(_time * 0.35) * 0.5, clampf(delta * 1.5, 0.0, 1.0))
			if _can_see_player():
				_go_chase()
		State.CHASE:
			var gone := not _targetable() or not _same_level(2.2) or dist > aggro_range * 1.5
			if gone or (leash_range > 0.0 and from_home.length() > leash_range and dist > strike_range * 1.5):
				state = State.RETURN
				_t = 0.0
				return
			_face(to_p, 2.2, delta)
			if dist > strike_range * 0.8:
				_walk(to_p, move_speed, delta)
			if dist <= strike_range and _t > 0.4:
				state = State.WINDUP
				_t = 0.0
				_struck = false
				_show_ring(true)
		State.WINDUP:
			_face(to_p, 1.2, delta)
			var f := clampf(_t / telegraph_time, 0.0, 1.0)
			_glow(f)
			_update_ring(f)
			if _t >= telegraph_time:
				state = State.STRIKE
				_t = 0.0
		State.STRIKE:
			if not _struck and _t >= 0.12:
				_struck = true
				_slam()
			if _t >= 0.3:
				state = State.RECOVER
				_t = 0.0
				_glow(0.0)
		State.RECOVER:
			if _t >= recover_time:
				_go_chase()
		State.RETURN:
			var back := home - position
			back.y = 0.0
			if back.length() < 0.4 * world_scale:
				state = State.IDLE
				return
			_face(back, 2.0, delta)
			if not _walk(back, move_speed, delta) and _t > 4.0:
				home = position
			if _can_see_player() and (leash_range <= 0.0 or (_player_pos() - home).length() < leash_range + aggro_range * 0.5):
				_go_chase()
		State.STAGGER:
			if _t >= 0.35:
				_go_chase()

func _slam_center() -> Vector3:
	return global_position + Vector3(sin(rotation.y), 0.0, cos(rotation.y)) * 1.1 * world_scale

func _show_ring(on: bool) -> void:
	if _ring_outer == null:
		return
	on = on and show_slam_floor_ring
	_ring_outer.visible = on
	_ring_inner.visible = on
	if on:
		_update_ring(0.0)

func _update_ring(f: float) -> void:
	if _ring_outer == null or not _ring_outer.visible:
		return
	var c := _slam_center()
	c.y = global_position.y + 0.04 * world_scale
	_ring_outer.global_position = c
	_ring_outer.scale = Vector3(slam_radius, 1.0, slam_radius)
	_ring_mat_o.albedo_color = Color(1.0, 0.45, 0.12, 0.12 + 0.14 * f)
	_ring_inner.global_position = c + Vector3(0.0, 0.01, 0.0)
	var r := maxf(slam_radius * f, 0.05)
	_ring_inner.scale = Vector3(r, 1.0, r)
	_ring_mat_i.albedo_color = Color(1.0, 0.62, 0.2, 0.22 + 0.25 * f)

func _slam() -> void:
	_show_ring(false)
	var c := _slam_center()
	c.y = global_position.y
	if _targetable():
		var to := _player_pos() - c
		var flat := Vector2(to.x, to.z).length()
		if flat <= slam_radius + 0.3 * world_scale and absf(to.y) < 1.8 * world_scale:
			hit_player.emit(self)
	_shockwave(c)

func _shockwave(c: Vector3) -> void:
	var par := get_parent()
	if par == null:
		return
	var torus := TorusMesh.new()
	torus.inner_radius = 0.86
	torus.outer_radius = 1.0
	torus.rings = 24
	torus.ring_segments = 6
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.85, 0.6, 0.75)
	var mi := MeshInstance3D.new()
	mi.mesh = torus
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	par.add_child(mi)
	mi.global_position = c + Vector3(0.0, 0.08 * world_scale, 0.0)
	mi.scale = Vector3(0.3, 0.25, 0.3)
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(slam_radius, 0.4, slam_radius), 0.32).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.36)
	tw.chain().tween_callback(mi.queue_free)
	# Dust and grit thrown up as cubes.
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = 26
	p.lifetime = 0.8
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = 1.0 * world_scale
	p.emission_ring_inner_radius = 0.4 * world_scale
	p.emission_ring_height = 0.05
	p.direction = Vector3.UP
	p.spread = 40.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 4.5
	p.gravity = Vector3(0.0, -12.0, 0.0)
	p.mesh = _fx_mesh("dust", 0.09 * world_scale)
	par.add_child(p)
	p.global_position = c + Vector3(0.0, 0.1, 0.0)
	p.emitting = true
	get_tree().create_timer(1.2).timeout.connect(p.queue_free)

func _shade(delta: float) -> void:
	var to_p := _flat_to_player()
	var dist := to_p.length()
	match state:
		State.IDLE:
			rotation.y += delta * 0.25
			if _can_see_player():
				_go_chase()
		State.CHASE:
			if not _targetable() or not _same_level(4.2) or dist > aggro_range * 1.8:
				state = State.IDLE
				return
			_face(to_p, 4.0, delta)
			var far := dist > 4.5 * world_scale or not _same_level(1.5)
			if far and _blink_cd <= 0.0 and _t > 0.5:
				if _begin_blink(true):
					return
			if dist > strike_range * 0.8:
				_walk(to_p, move_speed, delta)
			if dist <= strike_range and _same_level(1.5) and _t > 0.2:
				state = State.WINDUP
				_t = 0.0
				_struck = false
		State.WINDUP:
			_face(to_p, 6.0, delta)
			_glow(clampf(_t / telegraph_time, 0.0, 1.0))
			if _t >= telegraph_time:
				state = State.STRIKE
				_t = 0.0
		State.STRIKE:
			if not _struck and _t >= 0.1:
				_struck = true
				_try_hit(strike_range + 0.4 * world_scale, 0.2)
			if _t >= 0.26:
				state = State.RECOVER
				_t = 0.0
				_glow(0.0)
		State.RECOVER:
			if _t >= recover_time:
				if _blink_cd <= 0.0 and randf() < 0.45 and _begin_blink(false):
					return
				_go_chase()
		State.BLINK_OUT:
			var f := clampf(_t / 0.22, 0.0, 1.0)
			_fig.scale = Vector3(1.0 - f * 0.95, 1.0 + f * 0.7, 1.0 - f * 0.95) * world_scale
			if _t >= 0.22:
				position = _blink_to
				_target_y = _blink_to.y
				_vy = 0.0
				if to_p.length_squared() > 0.0:
					rotation.y = atan2(_flat_to_player().x, _flat_to_player().z)
				state = State.BLINK_IN
				_t = 0.0
				_puff()
		State.BLINK_IN:
			var f2 := clampf(_t / 0.22, 0.0, 1.0)
			_fig.scale = Vector3(0.05 + f2 * 0.95, 1.7 - f2 * 0.7, 0.05 + f2 * 0.95) * world_scale
			if _t >= 0.22:
				_fig.scale = Vector3.ONE * world_scale
				_blink_cd = teleport_cooldown
				if _blink_then_strike and _flat_to_player().length() <= strike_range * 1.3:
					state = State.WINDUP
					_struck = false
				else:
					state = State.CHASE
				_t = 0.0
		State.STAGGER:
			if _t >= 0.4:
				_go_chase()

## Picks a landing spot: beside Space Nomad (toward = true) or 4..6 m away from them; false when there is none.
func _begin_blink(toward: bool) -> bool:
	if world == null or not _targetable():
		return false
	var pp := _player_pos()
	var base_ang := atan2(position.x - pp.x, position.z - pp.z)
	var s := world_scale
	for i in 12:
		var ang := base_ang + randf_range(-1.9, 1.9)
		var r := randf_range(1.5, 2.1) * s if toward else randf_range(4.0, 6.0) * s
		var cand := Vector3(pp.x + sin(ang) * r, 0.0, pp.z + cos(ang) * r)
		var feet := pp.y if toward else _target_y
		var g := _ground_at(cand, feet + 0.3 * s)
		if g == -INF or absf(g - feet) > 1.0 * s:
			continue
		if is_nan(_spot_ok(Vector3(cand.x, 0.0, cand.z), g)):
			continue
		_blink_to = Vector3(cand.x, g, cand.z)
		_blink_then_strike = toward
		state = State.BLINK_OUT
		_t = 0.0
		_glow(1.0)
		_puff()
		return true
	_blink_cd = 0.8
	return false

## Shared particle cube meshes (one per kind and size) so every slam / blink burst reuses the same mesh and material.
static var _fx_meshes: Dictionary = {}

static func _fx_mesh(kind: String, size: float) -> BoxMesh:
	var key := "%s_%.3f" % [kind, size]
	if _fx_meshes.has(key):
		return _fx_meshes[key]
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE * size
	var m := StandardMaterial3D.new()
	if kind == "dust":
		m.albedo_color = Color(0.62, 0.58, 0.5)
		m.roughness = 1.0
	else:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(1.5, 0.5, 2.4)
	bm.material = m
	_fx_meshes[key] = bm
	return bm

func _puff() -> void:
	var par := get_parent()
	if par == null:
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = 18
	p.lifetime = 0.6
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.3, 1.0, 0.3) * world_scale
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.8
	p.gravity = Vector3.ZERO
	p.mesh = _fx_mesh("puff", 0.06 * world_scale)
	par.add_child(p)
	p.global_position = global_position + Vector3(0.0, 1.3 * world_scale, 0.0)
	p.emitting = true
	get_tree().create_timer(0.9).timeout.connect(p.queue_free)

func _mite(delta: float) -> void:
	var to_p := _flat_to_player()
	var dist := to_p.length()
	match state:
		State.IDLE:
			_idle_roam(delta, 1.6 * world_scale, 1.4 * world_scale)
			if _can_see_player():
				_go_chase()
		State.CHASE:
			if not _targetable() or not _same_level(2.2) or dist > aggro_range * 1.8:
				state = State.IDLE
				home = position
				return
			var zig := to_p.normalized().rotated(Vector3.UP, sin(_time * 7.0) * 0.6)
			_face(zig, 10.0, delta)
			_walk(zig, move_speed * (1.15 if fmod(_time, 0.9) < 0.5 else 0.7), delta)
			if dist <= strike_range and _bite_cd <= 0.0 and _same_level(1.2):
				_bite_cd = 1.1
				_try_hit(strike_range + 0.3 * world_scale, -0.2)
				state = State.BACKOFF
				_t = 0.0
		State.BACKOFF:
			_walk(-to_p, move_speed * 0.8, delta)
			_face(to_p, 6.0, delta)
			if _t >= 0.6:
				_go_chase()
		State.STAGGER:
			if _t < 0.15:
				_walk(-to_p, 2.5 * world_scale, delta)
			if _t >= 0.35:
				_go_chase()

# ---------------------------------------------------------------- animation

func _animate(delta: float) -> void:
	if _fig == null:
		return
	var walk_rate := {Kind.FARMHAND: 7.5, Kind.SENTINEL: 4.2, Kind.SHADE: 3.0, Kind.MITE: 22.0}
	_phase += delta * float(walk_rate[kind]) * (0.25 + _moving)
	var sw := sin(_phase) * _moving
	_lean = lerpf(_lean, 0.0, clampf(delta * 6.0, 0.0, 1.0))
	match kind:
		Kind.FARMHAND:
			_anim_farmhand(sw, delta)
		Kind.SENTINEL:
			_anim_sentinel(sw, delta)
		Kind.SHADE:
			_anim_shade(sw, delta)
		Kind.MITE:
			_anim_mite(sw, delta)

func _set_arm(i: int, a: float, delta: float, rate: float = 14.0) -> void:
	if i < _arms.size():
		_arms[i].rotation.x = lerpf(_arms[i].rotation.x, a, clampf(delta * rate, 0.0, 1.0))

func _anim_farmhand(sw: float, delta: float) -> void:
	_legs[0].rotation.x = sw * 0.6
	_legs[1].rotation.x = -sw * 0.6
	_fig.position.y = absf(sin(_phase)) * 0.045 * _moving * world_scale
	var arm_r := -sw * 0.25 + 0.12
	var tool_b := -0.35
	var arm_l := sw * 0.5
	var lean := 0.0
	match state:
		State.WINDUP:
			var f := clampf(_t / telegraph_time, 0.0, 1.0)
			var e := 1.0 - (1.0 - f) * (1.0 - f)
			if _thrust:
				arm_r = lerpf(0.12, 0.75, e)
				tool_b = lerpf(-0.35, -0.08, e)
				lean = -0.12 * e
			else:
				arm_r = lerpf(0.12, -2.75, e)
				tool_b = lerpf(-0.35, -3.4, e)
				lean = -0.16 * e
			arm_l = lerpf(0.0, -0.7, e)
		State.STRIKE:
			var f2 := clampf(_t / 0.12, 0.0, 1.0)
			if _thrust:
				arm_r = lerpf(0.75, -1.35, f2)
				tool_b = lerpf(-0.08, 0.05, f2)
				lean = 0.2 * f2
			else:
				arm_r = lerpf(-2.75, -0.95, f2)
				tool_b = lerpf(-3.4, 0.55, f2)
				lean = 0.22 * f2
			arm_l = -0.5
		State.RECOVER:
			var f3 := clampf(_t / maxf(recover_time, 0.1), 0.0, 1.0)
			arm_r = lerpf(-1.1 if _thrust else -0.95, 0.12, f3)
			tool_b = lerpf(0.05 if _thrust else 0.55, -0.35, f3)
			lean = 0.2 * (1.0 - f3)
		State.STAGGER:
			lean = -0.3 * (1.0 - clampf(_t / 0.5, 0.0, 1.0))
	var rate := 40.0 if state == State.STRIKE else 14.0
	_set_arm(0, arm_r, delta, rate)
	_set_arm(1, arm_l, delta)
	if _tool != null:
		_tool.rotation.x = tool_b - _arms[0].rotation.x
	_torso.rotation.x = lerpf(_torso.rotation.x, lean + _lean, clampf(delta * 12.0, 0.0, 1.0))
	if _head != null:
		_head.rotation.y = sin(_time * 0.7 + variant) * 0.25 if state == State.IDLE else 0.0

func _anim_sentinel(sw: float, delta: float) -> void:
	_legs[0].rotation.x = sw * 0.35
	_legs[1].rotation.x = -sw * 0.35
	_fig.position.y = absf(sin(_phase)) * 0.06 * _moving * world_scale
	_torso.rotation.z = sin(_phase) * 0.05 * _moving
	var arm := -sw * 0.22
	var elbow := -0.15
	var lean := 0.0
	match state:
		State.WINDUP:
			var e := 1.0 - pow(1.0 - clampf(_t / telegraph_time, 0.0, 1.0), 2.0)
			arm = lerpf(0.0, -2.85, e)
			elbow = lerpf(-0.15, -0.35, e)
			lean = -0.14 * e
		State.STRIKE:
			var f := clampf(_t / 0.12, 0.0, 1.0)
			arm = lerpf(-2.85, -0.55, f)
			elbow = lerpf(-0.35, -0.05, f)
			lean = 0.26 * f
		State.RECOVER:
			var f2 := clampf(_t / maxf(recover_time, 0.1), 0.0, 1.0)
			arm = lerpf(-0.55, 0.0, f2 * f2)
			lean = 0.26 * (1.0 - f2)
		State.IDLE:
			arm = sin(_time * 0.8) * 0.03
	var rate := 45.0 if state == State.STRIKE else 10.0
	for i in _arms.size():
		_set_arm(i, arm, delta, rate)
		_elbows[i].rotation.x = lerpf(_elbows[i].rotation.x, elbow, clampf(delta * rate, 0.0, 1.0))
	_torso.rotation.x = lerpf(_torso.rotation.x, lean + _lean * 0.4, clampf(delta * 10.0, 0.0, 1.0))

func _anim_shade(sw: float, delta: float) -> void:
	_torso.position.y = 0.35 + sin(_time * 1.7) * 0.07
	for i in _tail.size():
		_tail[i].rotation.z = sin(_time * 2.2 - i * 0.7) * (0.08 + i * 0.05)
		_tail[i].rotation.x = sin(_time * 1.6 - i * 0.9) * (0.06 + i * 0.04)
	var arm_r := 0.15 + sw * 0.25
	var arm_l := 0.15 - sw * 0.25
	var elbow := -0.25
	var lean := 0.08 * _moving
	match state:
		State.WINDUP:
			var e := clampf(_t / maxf(telegraph_time, 0.05), 0.0, 1.0)
			arm_r = lerpf(0.15, -2.3, e)
			arm_l = lerpf(0.15, -1.5, e)
			elbow = lerpf(-0.25, -0.9, e)
			lean = -0.1 * e
		State.STRIKE:
			var f := clampf(_t / 0.14, 0.0, 1.0)
			arm_r = lerpf(-2.3, -0.3, f)
			arm_l = lerpf(-1.5, -0.6, clampf((_t - 0.06) / 0.14, 0.0, 1.0))
			elbow = lerpf(-0.9, -0.1, f)
			lean = 0.25 * f
		State.IDLE:
			arm_r = 0.1 + sin(_time * 0.9) * 0.05
			arm_l = 0.1 + sin(_time * 0.9 + 1.3) * 0.05
	var rate := 45.0 if state == State.STRIKE else 12.0
	_set_arm(0, arm_r, delta, rate)
	_set_arm(1, arm_l, delta, rate)
	for el in _elbows:
		el.rotation.x = lerpf(el.rotation.x, elbow, clampf(delta * rate, 0.0, 1.0))
	_torso.rotation.x = lerpf(_torso.rotation.x, lean + _lean, clampf(delta * 10.0, 0.0, 1.0))
	if _head != null:
		_head.rotation.z = sin(_time * 0.6) * 0.06

func _anim_mite(sw: float, _delta: float) -> void:
	for i in _mite_legs.size():
		var side := 1.0 if i < 3 else -1.0
		_mite_legs[i].rotation.y = sin(_phase + float(i % 3) * 2.1 + (PI if side < 0.0 else 0.0)) * 0.45 * (0.3 + _moving)
	for i in _feelers.size():
		_feelers[i].rotation.x = -0.5 + sin(_time * 9.0 + i * 1.7) * 0.18
	_fig.position.y = absf(sw) * 0.02 * world_scale
	_torso.rotation.x = -0.25 if state == State.BACKOFF else (0.15 if state == State.CHASE and _bite_cd > 0.8 else 0.0)

# ---------------------------------------------------------------- damage hooks

func _can_be_hit() -> bool:
	return state != State.BLINK_OUT and state != State.BLINK_IN and state != State.DEAD

func _on_hit() -> void:
	_hits_taken += 1
	if hp <= 0.0:
		return
	if state == State.IDLE or state == State.RETURN:
		_go_chase()
	match kind:
		Kind.SENTINEL:
			_lean = -0.08 # rocks, rarely breaks its stride
			if _hits_taken % 4 == 0 and state == State.CHASE:
				state = State.STAGGER
				_t = 0.0
		Kind.SHADE:
			if _blink_cd <= 0.0 and state != State.WINDUP and randf() < 0.35 and _begin_blink(false):
				return
			if _stagger_cd <= 0.0 and state != State.WINDUP:
				state = State.STAGGER
				_t = 0.0
				_stagger_cd = 1.2
				_lean = -0.3
		_:
			if _stagger_cd <= 0.0 and state != State.WINDUP and state != State.STRIKE:
				state = State.STAGGER
				_t = 0.0
				_stagger_cd = 1.0
				_lean = -0.3
				_glow(0.0)

func _body_active() -> bool:
	return alive and state != State.BLINK_OUT and state != State.BLINK_IN

func _body_pinned() -> bool:
	return kind == Kind.SENTINEL and (state == State.IDLE or state == State.WINDUP or state == State.STRIKE)

## A neighbour's push only lands where this mob could have walked.
func _body_push(offset: Vector3) -> void:
	var par := get_parent() as Node3D
	var off := par.global_basis.inverse() * offset if par != null else offset
	off.y = 0.0
	var np := position + off
	var g := _spot_ok(np, _target_y)
	if not is_nan(g):
		position.x = np.x
		position.z = np.z
		_target_y = g

func _clamp_field() -> void:
	pass

func reset_to_idle() -> void:
	super.reset_to_idle()
	_glow(0.0)
	_show_ring(false)
	if _fig != null:
		_fig.scale = Vector3.ONE * world_scale
	if state == State.BLINK_OUT or state == State.BLINK_IN:
		state = State.CHASE
	elif state != State.IDLE and state != State.DEAD:
		state = State.RECOVER

## Its own chip burst (chip_reward_min..max) and potion roll, then a death that fits the figure.
func _die() -> void:
	if alive and is_inside_tree() and chip_reward_max > 0 and not has_meta(&"_chips_dropped"):
		set_meta(&"_chips_dropped", true)
		var lo := mini(chip_reward_min, chip_reward_max)
		var hi := maxi(chip_reward_min, chip_reward_max)
		var count := randi_range(maxi(lo, 0), maxi(hi, 0))
		var origin := get_hit_center()
		var parent: Node = get_tree().current_scene if get_tree().current_scene != null else get_parent()
		for i in count:
			var chip := Node3D.new()
			chip.set_script(load(DataChips.PICKUP_SCRIPT_PATH))
			chip.set("magnet_radius", DataChips.chip_magnet_radius)
			chip.set("is_magenta", i % 2 == 1)
			parent.add_child(chip)
			var ang := randf() * TAU
			chip.global_position = origin + Vector3(cos(ang) * 0.25, 0.1, sin(ang) * 0.25)
			chip.set("burst_velocity", Vector3(cos(ang) * randf_range(1.2, 2.4), randf_range(2.2, 3.6), sin(ang) * randf_range(1.2, 2.4)))
		DataChips._maybe_drop_potion(parent, origin)
	alive = false
	state = State.DEAD
	remove_from_group("blade_target")
	_glow(0.0)
	_show_ring(false)
	_spark_burst(true)
	DataChips.on_enemy_defeated(self)
	defeated.emit(self)
	var tw := create_tween()
	match kind:
		Kind.FARMHAND:
			tw.tween_property(_fig, "rotation:x", -1.45, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.tween_interval(0.7)
			tw.tween_property(_fig, "scale", Vector3.ONE * 0.02, 0.3).set_ease(Tween.EASE_IN)
		Kind.SENTINEL:
			tw.set_parallel(true)
			tw.tween_property(_torso, "rotation:x", 0.45, 0.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.tween_property(_fig, "position:y", -1.4 * world_scale, 1.6).set_delay(0.4).set_ease(Tween.EASE_IN)
			tw.chain().tween_property(_fig, "scale", Vector3.ONE * 0.02, 0.25)
			_shockwave(global_position)
		Kind.SHADE:
			_puff()
			tw.tween_property(_fig, "scale", Vector3(0.03, 1.8, 0.03) * world_scale, 0.3).set_ease(Tween.EASE_IN)
			if _motes != null:
				_motes.emitting = false
		_:
			tw.tween_property(_fig, "rotation:z", PI, 0.25)
			tw.tween_interval(0.5)
			tw.tween_property(_fig, "scale", Vector3.ONE * 0.02, 0.25)
	tw.chain().tween_callback(queue_free)
