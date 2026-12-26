extends Node
## Autoload: floats a small billboard health bar above every enemy in the "blade_target" group that has an `hp` and `alive`
## property, so no enemy script needs editing. The bar is a child of the enemy (follows it, shrinks with its death tween) and
## is read-only: it just displays `hp` against `max_hp` (if the enemy has one) or the highest hp seen. Surge (reactor_boss) has
## his own top-of-screen bar, and spores / tutorial dummies are skipped.

const SKIP_SCRIPTS: PackedStringArray = ["reactor_boss.gd", "frost_boss.gd", "conductor_boss.gd", "knight_boss.gd", "pirate_boss.gd", "mutant_boss.gd", "techno_angler_boss.gd", "kaiju_boss.gd", "jungle_spore.gd", "tutorial_target.gd"]
const BAR_W := 0.9
const BAR_H := 0.09
const GAP := 0.04
const MAX_SEGMENTS := 12
const BAR_NAME := "EnemyHealthBar"

var _bars: Dictionary = {} # enemy instance id -> {enemy, root, fill, max}
var _scan_t: float = 0.0
var _bg_mat: StandardMaterial3D
var _fill_mat: StandardMaterial3D
var _trail_mat: StandardMaterial3D

func _ready() -> void:
	_bg_mat = _make_mat(Color(0.05, 0.05, 0.07), 0)
	_trail_mat = _make_mat(Color(1.0, 0.95, 0.8), 1)
	_fill_mat = _make_mat(Color(0.9, 0.15, 0.15), 2)

func _make_mat(col: Color, prio: int) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = col
	m.no_depth_test = true
	m.render_priority = prio
	return m

func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = 0.2
		_scan()
	for id in _bars.keys():
		var b: Dictionary = _bars[id]
		var e: Node3D = b["enemy"] if is_instance_valid(b["enemy"]) else null
		if e == null or not _is_live(e):
			if is_instance_valid(b["root"]):
				b["root"].queue_free()
			_bars.erase(id)
			continue
		var segs: Array = b["segs"]
		var trails: Array = b["trails"]
		var per: float = b["max"] / float(segs.size())
		var hp := float(e.get("hp"))
		var root: Node3D = b["root"]
		# Face the camera as ONE rigid unit (billboarding each quad separately made the pieces drift apart).
		if cam != null:
			root.global_basis = cam.global_basis.orthonormalized()
		# Hit effect: the lost portion lingers as a pale trail that drains away, and the whole bar shakes briefly.
		if hp < b["last_hp"] - 0.001:
			b["hold"] = 0.12
			b["shake"] = 0.18
		b["last_hp"] = hp
		b["hold"] = maxf(b["hold"] - delta, 0.0)
		if b["hold"] <= 0.0:
			b["trail"] = maxf(hp, b["trail"] - b["max"] * 2.5 * delta)
		b["trail"] = maxf(b["trail"], hp)
		b["shake"] = maxf(b["shake"] - delta, 0.0)
		var sh: float = b["shake"]
		var jitter := Vector3(sin(Time.get_ticks_msec() * 0.09), cos(Time.get_ticks_msec() * 0.13), 0.0) * sh * 0.25
		root.position = b["base_pos"] + root.get_parent().global_basis.inverse() * (cam.global_basis * jitter if cam != null else jitter)
		for i in segs.size():
			var f := clampf((hp - per * i) / per, 0.0, 1.0)
			var tf := clampf((b["trail"] - per * i) / per, 0.0, 1.0)
			_set_seg(segs[i], f, b["x0"][i], b["sw"])
			_set_seg(trails[i], tf, b["x0"][i], b["sw"])

func _set_seg(seg: MeshInstance3D, f: float, x0: float, sw: float) -> void:
	seg.visible = f > 0.0
	seg.scale.x = maxf(f, 0.001)
	seg.position.x = x0 - sw * 0.5 * (1.0 - f)

func _is_live(e: Node3D) -> bool:
	return e.is_inside_tree() and bool(e.get("alive")) and float(e.get("hp")) > 0.0

func _scan() -> void:
	for n in get_tree().get_nodes_in_group("blade_target"):
		var e := n as Node3D
		if e == null or _bars.has(e.get_instance_id()):
			continue
		if e.get("hp") == null or e.get("alive") == null or not _is_live(e):
			continue
		var sp = e.get_script()
		if sp != null and SKIP_SCRIPTS.has(String(sp.resource_path).get_file()):
			continue
		_add_bar(e)

func _add_bar(e: Node3D) -> void:
	var top := 1.8
	if e.has_method("get_hit_center"):
		top = maxf((e.get_hit_center() - e.global_position).y * 2.0, 1.2)
	var root := Node3D.new()
	root.name = BAR_NAME
	root.position = Vector3(0.0, top + 0.35, 0.0)
	var mx: float = float(e.get("max_hp")) if e.get("max_hp") != null else 0.0
	var max_hp := maxf(mx, float(e.get("hp")))
	# One segment per hit it takes to kill (capped so huge-HP enemies stay readable).
	var n := clampi(ceili(max_hp - 0.001), 1, MAX_SEGMENTS)
	var bg := _quad(Vector2(BAR_W + 0.06, BAR_H + 0.06), _bg_mat)
	root.add_child(bg)
	var sw := (BAR_W - GAP * (n - 1)) / float(n)
	var segs: Array = []
	var trails: Array = []
	var x0: Array = []
	for i in n:
		var seg := _quad(Vector2(sw, BAR_H), _fill_mat)
		var trail := _quad(Vector2(sw, BAR_H), _trail_mat)
		var cx := -BAR_W * 0.5 + sw * 0.5 + i * (sw + GAP)
		seg.position = Vector3(cx, 0.0, 0.002)
		trail.position = Vector3(cx, 0.0, 0.001)
		root.add_child(trail)
		root.add_child(seg)
		segs.append(seg)
		trails.append(trail)
		x0.append(cx)
	e.add_child(root)
	_bars[e.get_instance_id()] = {"enemy": e, "root": root, "segs": segs, "trails": trails, "base_pos": root.position, "last_hp": float(e.get("hp")), "trail": float(e.get("hp")), "hold": 0.0, "shake": 0.0, "x0": x0, "sw": sw, "max": max_hp}

func _quad(size: Vector2, mat: Material) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
