extends "res://scripts/car_base.gd"
## Weapon Proving Range: a standalone preview of weapon_archetypes_manager.gd. Dev tool: it is not in the car pool and nothing
## in the game loads it. Open scenes/tools/weapon_archetypes_preview.tscn and press F6.
##
## It is built on car_base.gd, so Space Nomad, Over Charge, the HP Stim-Pack key, the DATA CHIPS counter, item pop-ups, the
## room-entry banner, train_car_wobble and the EXIT gate all run exactly as in a real car while you try the weapons:
##   Z / C        previous / next weapon          TAB   switch sheet (melee <-> thrown / ranged / ordnance)
##   Left click   attack (hold for the chainsaw and machine gun)      B   back to the game's own Laser Light Blade
##   G            cycle the weapon element (Fire / Water / Earth / Frozen / Poison)
##   T            hitbox overlay on / off         R     reset the training drones
## Both side walls carry a board with every weapon model, numbered like the concept sheets, with its knockback tier.
## Training drones slide back by their tier distance, stop at walls and at each other, then hover back to their posts.
## Scrap `dummies_to_unlock_exit` drones and the EXIT opens, as in any car.

const Manager := preload("res://scripts/weapon_archetypes_manager.gd")
const Dummy := preload("res://scripts/tools/weapon_range_dummy.gd")
const Kit := preload("res://scripts/weapon_archetype_models.gd")
const Fx := preload("res://scripts/weapon_archetype_projectile.gd")
const HoldPoses := preload("res://scripts/weapon_hold_poses.gd")

const FIRING_Z := 12.0
const ELEMENT_CYCLE := ["Fire", "Water", "Earth", "Frozen", "Poison"]

@export_group("Preview Range")
## Weapon held when the range opens ("" = the game's Laser Light Blade).
@export var start_weapon: String = "katana"
@export var dummy_hp: float = 16.0
@export var dummies_to_unlock_exit: int = 6
@export var dummy_respawn_delay: float = 2.5
## Floor footprint of the selected weapon's hitbox, drawn under Space Nomad.
@export var show_hitbox_overlay: bool = true
## Floating "MEDIUM 1.9 m" read-outs and skid lines when a drone is knocked back.
@export var show_knockback_markers: bool = true
## Seconds the 45-weapon boards take to appear (0 = build them at once; raise on slow machines).
@export var build_boards: bool = true
## Size of the weapon in Space Nomad's hand. The hand mount shrinks models (the Laser Light Blade is built for it), so the
## archetype models are scaled back up to keep a greatsword longer than a katana at their true proportions.
@export var held_weapon_scale: float = 1.4
## Rarity the held weapon starts in (0 Common .. 4 Legendary); keys 1-5 change it.
@export_range(0, 4) var start_rarity: int = 0
## The Rarity Rack by the start shows the selected weapon in all five rarities.
@export var build_rarity_rack: bool = true
@export var rarity_rack_spin_speed: float = 0.5

var mgr: Node
var weapon_id: String = ""
var dummies: Array[Node3D] = []
var _held: Node3D
var holds: Node # weapon_hold_poses.gd: the stance Space Nomad takes for the selected weapon
var _card: PanelContainer
var _card_labels: Dictionary = {}
var _overlay: MeshInstance3D
var _overlay_key: String = ""
var _tracks: Dictionary = {}
var _posts: Array = []
var _hit_frame: int = -1
var _tick_count: int = 0
var _orig_element: String = ""
var _grid_shader: Shader
var _rack: Array = [] # per plinth: {tier, holder, ring, plinth, label}
## "rarity" = the rack shows the five rarities of the held element; "element" = the five elements of the held rarity (H).
var rack_mode: String = "rarity"
var _holo_shader: Shader

func _init_theme() -> void:
	car_title = "PROVING RANGE"
	car_display_name = "Weapon Proving Range"
	car_element = "None"
	accent = Color(0.2, 0.85, 1.0)
	sky_top = Color(0.01, 0.015, 0.04)
	sky_horizon = Color(0.04, 0.07, 0.13)
	fog_color = Color(0.03, 0.06, 0.11)
	fog_density = 0.006
	light_color = Color(0.75, 0.85, 1.0)
	light_energy = 0.55
	ambient_energy = 1.1
	wall_color = Color(0.1, 0.12, 0.17)
	floor_color = Color(0.04, 0.06, 0.1)
	has_ceiling = false
	player_start = Vector3(0.0, 0.05, 15.0)

# ---------------------------------------------------------------- world

func _grid() -> Shader:
	if _grid_shader == null:
		_grid_shader = Shader.new()
		_grid_shader.code = """shader_type spatial;
uniform vec3 base : source_color = vec3(0.03, 0.05, 0.09);
uniform vec3 ink : source_color = vec3(0.1, 0.5, 0.85);
uniform float cell = 2.0;
uniform float use_uv = 0.0;
uniform vec2 uv_size = vec2(1.0, 1.0);
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
float grid(vec2 p, float w) {
	vec2 g = abs(fract(p - 0.5) - 0.5) / (fwidth(p) * w);
	return 1.0 - min(min(g.x, g.y), 1.0);
}
void fragment() {
	vec2 p = mix(wp.xz, UV * uv_size, use_uv);
	float major = grid(p / cell, 1.6);
	float minor = grid(p / (cell * 0.25), 1.0) * 0.22;
	float g = max(major, minor);
	ALBEDO = base + ink * g * 0.2;
	EMISSION = ink * g * 0.55;
	ROUGHNESS = 0.32;
	METALLIC = 0.45;
}
"""
	return _grid_shader

func _build_world() -> void:
	_build_shell(false)
	# Blueprint-grid floor (same collision as the stock ground).
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	var gmi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(CORRIDOR_HALF_WIDTH * 2.0 + 0.6, (Z_MAX - Z_MIN) + 0.6)
	var gmat := ShaderMaterial.new()
	gmat.shader = _grid()
	pm.material = gmat
	gmi.mesh = pm
	ground.add_child(gmi)
	ground.position = Vector3(0.0, 0.0, (Z_MAX + Z_MIN) * 0.5)
	var gcs := CollisionShape3D.new()
	var gshape := BoxShape3D.new()
	gshape.size = Vector3(64.0, 0.4, (Z_MAX - Z_MIN) + 28.0)
	gcs.shape = gshape
	gcs.position = Vector3(0.0, -0.2, 0.0)
	ground.add_child(gcs)
	world_root.add_child(ground)
	_build_lane_marks()
	_build_blast_wall()
	# Overhead work lights down the range.
	for i in 7:
		var z := 14.0 - float(i) * 13.0
		_add_light(world_root, Vector3(0.0, 6.2, z), Color(0.7, 0.85, 1.0), 2.4, 16.0)
		for sx in [-1.0, 1.0]:
			var truss := Kit.tube(world_root, Vector3(float(sx) * CORRIDOR_HALF_WIDTH, 6.6, z), Vector3(0.0, 6.9, z), 0.07, Kit.dark())
			truss.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		Kit.box(world_root, Vector3(2.4, 0.12, 0.5), Vector3(0.0, 6.78, z), Kit.dark())
		Kit.box(world_root, Vector3(2.2, 0.03, 0.36), Vector3(0.0, 6.71, z), Kit.glow(Color(0.75, 0.9, 1.0), 2.5))

## Firing line and distance marks every 2 m, so reach and range can be read off the floor.
func _build_lane_marks() -> void:
	var line := Kit.glow(accent, 1.6)
	Kit.box(world_root, Vector3(CORRIDOR_HALF_WIDTH * 2.0 - 1.0, 0.012, 0.09), Vector3(0.0, 0.008, FIRING_Z), Kit.glow(Color(1.0, 0.8, 0.25), 1.8))
	var fl := _add_label3d(world_root, "FIRING LINE", Vector3(-7.5, 0.02, FIRING_Z + 0.45), Color(1.0, 0.8, 0.25), 64, 0.006)
	fl.rotation.x = -PI * 0.5
	for d in range(2, 61, 2):
		var z := FIRING_Z - float(d)
		var big := d % 10 == 0
		Kit.box(world_root, Vector3(6.0 if big else 2.4, 0.01, 0.05 if big else 0.03), Vector3(0.0, 0.007, z), line)
		if big or d <= 8:
			var l := _add_label3d(world_root, "%d M" % d, Vector3(3.6 if big else 1.8, 0.02, z + 0.02), accent, 72 if big else 48, 0.006)
			l.rotation.x = -PI * 0.5

## A waist-high blast wall on the right: something solid to throw past, bounce grenades off and knock drones into.
func _build_blast_wall() -> void:
	var root := StaticBody3D.new()
	root.name = "BlastWall"
	root.position = Vector3(8.6, 0.0, 0.0)
	world_root.add_child(root)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(5.0, 1.7, 0.36)
	cs.shape = sh
	cs.position = Vector3(0.0, 0.85, 0.0)
	root.add_child(cs)
	var panel := Kit.B(root, Kit.P([-2.5, 0.0, 2.5, 0.0, 2.5, 1.45, 2.2, 1.7, -2.2, 1.7, -2.5, 1.45]), 0.36, Kit.dark(), 0.07)
	panel.name = "Panel"
	for x in [-2.0, -1.0, 0.0, 1.0, 2.0]:
		Kit.box(root, Vector3(0.12, 1.5, 0.42), Vector3(x, 0.8, 0.0), Kit.steel())
		for z in [-0.215, 0.215]:
			Kit.box(root, Vector3(0.03, 1.1, 0.012), Vector3(x, 0.8, z), Kit.glow(Color(1.0, 0.55, 0.1), 1.8))
	Kit.box(root, Vector3(5.0, 0.07, 0.44), Vector3(0.0, 0.04, 0.0), Kit.steel())
	for z in [-0.19, 0.19]:
		var l := _add_label3d(root, "BLAST WALL", Vector3(0.5, 1.3, z * 1.02), Color(1.0, 0.55, 0.1), 56, 0.005)
		l.rotation.y = 0.0 if z > 0.0 else PI

# ---------------------------------------------------------------- set-up

func _post_build() -> void:
	mgr = Manager.new()
	mgr.name = "WeaponArchetypesManager"
	add_child(mgr)
	mgr.connect("weapon_hit", _on_weapon_hit)
	mgr.connect("knockback_applied", _on_knockback)
	mgr.connect("knockback_blocked", _on_knockback_blocked)
	var el := get_node_or_null("/root/Elements")
	if el != null:
		_orig_element = str(el.get("starting_weapon_element"))
	mobs_total = maxi(dummies_to_unlock_exit, 1)
	# Drone posts: a melee trio at arm's length, a tight pack for sweeps and dominoes, one by the right wall, one behind the
	# blast wall, and a line down-range for throws and guns.
	_posts = [
		[Vector3(0.0, 0.0, 11.2), "Fire"], [Vector3(-2.1, 0.0, 10.6), "Water"], [Vector3(2.1, 0.0, 10.6), "Earth"],
		[Vector3(-6.0, 0.0, 8.6), "Earth"], [Vector3(-6.0, 0.0, 7.4), "Fire"], [Vector3(-6.9, 0.0, 8.0), "Water"],
		[Vector3(11.3, 0.0, 12.6), "Fire"], [Vector3(8.6, 0.0, -1.7), "Water"],
		[Vector3(3.5, 0.0, 4.0), "Earth"], [Vector3(0.0, 0.0, -2.0), "Fire"], [Vector3(-3.5, 0.0, -8.0), "Water"],
		[Vector3(1.5, 0.0, -16.0), "Earth"],
	]
	for i in _posts.size():
		_spawn_dummy(i)
	if build_boards:
		_build_board(mgr.call("ids_for_sheet", 1), "SHEET 1 // MELEE  #1-20", Vector3(-CORRIDOR_HALF_WIDTH + 0.02, 0.5, 6.5), PI * 0.5, 1.25)
		_build_board(mgr.call("ids_for_sheet", 2), "SHEET 2 // THROWN, RANGED AND ORDNANCE  #1-25 (+ SNIPER)", Vector3(CORRIDOR_HALF_WIDTH - 0.02, 0.5, 6.5), -PI * 0.5, 0.92)
	_build_card()
	mgr.set("active_rarity", clampi(start_rarity, 0, 4))
	if build_rarity_rack:
		_build_rarity_rack()
	select_weapon(start_weapon if mgr.call("has_weapon", start_weapon) else "")

func _exit_tree() -> void:
	var el := get_node_or_null("/root/Elements")
	if el != null and _orig_element != "":
		el.set("starting_weapon_element", _orig_element) # hand the game back the element it had

func _spawn_dummy(index: int) -> void:
	var spot: Array = _posts[index]
	var el := get_node_or_null("/root/Elements")
	var col: Color = el.call("element_color", str(spot[1])) if el != null else accent
	var e := _spawn_enemy(Dummy, {
		"hp": dummy_hp, "contact_damage": 0.0, "enemy_element": str(spot[1]), "bounds": _enemy_bounds(),
		"post": spot[0], "ring_color": col, "spark_color": Color(col.r, col.g, col.b) * 2.0,
	}, spot[0], PI, "RangeDrone%d" % index, false)
	e.set_meta("post_index", index)
	dummies.append(e)

func _on_enemy_defeated(e: Node3D) -> void:
	dummies.erase(e)
	_tracks.erase(e.get_instance_id())
	super._on_enemy_defeated(e)
	var index := int(e.get_meta("post_index", 0))
	get_tree().create_timer(maxf(dummy_respawn_delay, 0.1)).timeout.connect(func() -> void:
		if is_inside_tree() and not is_exiting:
			_spawn_dummy(index))

func _counter_text() -> String:
	return "EXIT LOCKED // SCRAP %d MORE TRAINING DRONES" % _mobs_left()

func _start_prompt() -> String:
	return "LEFT CLICK TO ATTACK"

func _hidden_chest_pos() -> Vector3:
	return Vector3(-CORRIDOR_HALF_WIDTH + 1.6, 0.0, Z_MIN + 1.5)

# ---------------------------------------------------------------- weapon boards

## A wall board laid out like the concept sheets: five columns, numbered cells, each weapon's model and knockback tier.
func _build_board(ids: Array, title: String, origin: Vector3, yaw: float, cell_h: float) -> void:
	var cols := 5
	var cell := Vector2(1.7, cell_h)
	var rows := int(ceil(float(ids.size()) / float(cols)))
	var size := Vector2(float(cols) * cell.x, float(rows) * cell.y)
	var board := Node3D.new()
	board.name = "WeaponBoard"
	world_root.add_child(board)
	board.position = origin
	board.rotation.y = yaw
	var back := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = size + Vector2(0.3, 0.3)
	var mat := ShaderMaterial.new()
	mat.shader = _grid()
	mat.set_shader_parameter("use_uv", 1.0)
	mat.set_shader_parameter("uv_size", qm.size)
	mat.set_shader_parameter("cell", 0.5)
	mat.set_shader_parameter("base", Color(0.025, 0.045, 0.085))
	mat.set_shader_parameter("ink", Color(0.07, 0.3, 0.55))
	qm.material = mat
	back.mesh = qm
	back.position = Vector3(0.0, size.y * 0.5, 0.0)
	board.add_child(back)
	var frame := Kit.glow(accent, 1.3)
	for i in cols + 1:
		Kit.box(board, Vector3(0.018, size.y, 0.012), Vector3(-size.x * 0.5 + float(i) * cell.x, size.y * 0.5, 0.008), frame)
	for j in rows + 1:
		Kit.box(board, Vector3(size.x, 0.018, 0.012), Vector3(0.0, float(j) * cell.y, 0.008), frame)
	var head := _add_label3d(board, title, Vector3(0.0, size.y + 0.34, 0.03), accent, 60, 0.0052)
	head.outline_size = 10
	head.outline_modulate = Color(0.0, 0.05, 0.1)
	for i in ids.size():
		var id: String = ids[i]
		var d: Dictionary = mgr.call("get_archetype", id)
		var c := Vector3(-size.x * 0.5 + (float(i % cols) + 0.5) * cell.x, size.y - (float(i / cols) + 0.5) * cell.y, 0.0)
		var holder := Node3D.new()
		board.add_child(holder)
		var m: Node3D = mgr.call("build_model", id, -1)
		holder.add_child(m)
		var bb := Kit.bounds(m)
		var gun := bb.size.x > bb.size.y * 1.3
		var longest := maxf(bb.size.x, bb.size.y)
		m.position = -bb.get_center()
		if gun:
			holder.rotation.y = PI # barrel to the right, as on the sheet
		elif longest > 0.45:
			holder.rotation.z = -PI * 0.3 # diagonal, tip up and to the right
		var fit := minf(cell.x - 0.3, (cell.y - 0.3) * (1.6 if not gun and longest > 0.45 else 1.0))
		var s := fit / longest
		if gun: # long and low: fill the cell's width, keep clear of the two labels
			s = minf((cell.x - 0.28) / bb.size.x, (cell.y - 0.44) / maxf(bb.size.y, 0.01))
		holder.scale = Vector3.ONE * minf(s, 3.4)
		holder.position = c + Vector3(0.0, -0.06, 0.16)
		if id == "tonfa": # sold as a pair
			var twin: Node3D = mgr.call("build_model", id, -1)
			twin.position = m.position + Vector3(0.16, 0.0, -0.05)
			twin.rotation.y = PI
			twin.position.x += 0.02
			holder.add_child(twin)
		var num := _add_label3d(board, "%d. %s" % [int(d["number"]), str(d["name"]).to_upper()], c + Vector3(-cell.x * 0.5 + 0.07, cell.y * 0.5 - 0.1, 0.02),
			Color(0.9, 0.96, 1.0), 30, 0.0042)
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		num.outline_size = 6
		num.outline_modulate = Color(0.0, 0.04, 0.09)
		var tier := str(d["tier"])
		var tcol: Color = mgr.call("tier_color", tier)
		Kit.box(board, Vector3(cell.x - 0.12, 0.022, 0.014), c + Vector3(0.0, -cell.y * 0.5 + 0.05, 0.012), Kit.glow(tcol, 2.0))
		var tl := _add_label3d(board, "%s  //  %s" % [str(mgr.call("tier_label", tier)), str(d["range_label"]).to_upper()],
			c + Vector3(0.0, -cell.y * 0.5 + 0.13, 0.02), tcol, 20, 0.0042)
		tl.outline_size = 5
		tl.outline_modulate = Color(0.0, 0.03, 0.07)
		if tl.text.length() > 34: # long range names stay inside their cell
			tl.pixel_size *= 34.0 / float(tl.text.length())
	for k in 3:
		_add_light(board, Vector3(lerpf(-size.x * 0.35, size.x * 0.35, float(k) * 0.5), size.y * 0.55, 2.2), Color(0.85, 0.92, 1.0), 1.6, 6.5)

# ---------------------------------------------------------------- rarity rack

## Five display plinths along the back wall, Common to Legendary, each floating the selected weapon in that rarity.
func _build_rarity_rack() -> void:
	var rack := Node3D.new()
	rack.name = "RarityRack"
	world_root.add_child(rack)
	rack.position = Vector3(0.0, 0.0, Z_MAX - 1.2)
	rack.rotation.y = PI # faces down the range
	var head := _add_label3d(rack, "RARITY RACK  //  KEYS 1-5   H: ELEMENTS", Vector3(0.0, 2.6, 0.0), accent, 44, 0.005)
	head.outline_size = 8
	head.outline_modulate = Color(0.0, 0.05, 0.1)
	for t in 5:
		var col: Color = mgr.call("rarity_color", t)
		var p := Node3D.new()
		p.name = "Plinth_%d" % t
		rack.add_child(p)
		p.position = Vector3(float(t - 2) * 1.7, 0.0, 0.0)
		# Octagonal plinth: stepped base, fluted column, cap, glowing rings in the rarity colour.
		Kit.tube(p, Vector3(0, 0.0, 0), Vector3(0, 0.1, 0), 0.38, Kit.dark(), 0.35, 8)
		Kit.tube(p, Vector3(0, 0.1, 0), Vector3(0, 0.16, 0), 0.31, Kit.steel(), 0.29, 8)
		Kit.tube(p, Vector3(0, 0.16, 0), Vector3(0, 0.86, 0), 0.15, Kit.dark(), 0.11, 8)
		for k in 8:
			var a := TAU * float(k) / 8.0 + PI / 8.0
			Kit.tube(p, Vector3(cos(a) * 0.145, 0.2, sin(a) * 0.145), Vector3(cos(a) * 0.11, 0.82, sin(a) * 0.11), 0.014, Kit.steel(), -1.0, 6)
		Kit.tube(p, Vector3(0, 0.86, 0), Vector3(0, 0.95, 0), 0.25, Kit.dark(), 0.22, 8)
		Kit.tube(p, Vector3(0, 0.95, 0), Vector3(0, 0.98, 0), 0.19, Kit.steel(), 0.18, 8)
		var ring := Kit.tor(p, 0.33, 0.012, Vector3(0, 0.165, 0), Kit.glow(col, 2.4))
		var ring2 := Kit.tor(p, 0.22, 0.01, Vector3(0, 0.96, 0), Kit.glow(col, 2.4))
		# Holo cone the weapon floats in.
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.62
		cm.bottom_radius = 0.18
		cm.height = 1.4
		cm.cap_top = false
		cm.cap_bottom = false
		cm.radial_segments = 24
		var hm := ShaderMaterial.new()
		hm.shader = _holo()
		var lin := col.srgb_to_linear()
		hm.set_shader_parameter("tint", Vector3(lin.r, lin.g, lin.b))
		cm.material = hm
		cone.mesh = cm
		cone.position = Vector3(0, 0.99 + 0.7, 0)
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.add_child(cone)
		var lamp := _add_light(p, Vector3(0, 1.2, 0.0), col, 0.9, 2.4)
		var holder := Node3D.new()
		holder.position = Vector3(0, 1.62, 0)
		p.add_child(holder)
		var lab := _add_label3d(p, str(mgr.call("rarity_name", t)).to_upper(), Vector3(0, 0.5, 0.2), col.lightened(0.15), 30, 0.0042)
		lab.outline_size = 7
		lab.outline_modulate = Color(0.0, 0.03, 0.07)
		lab.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = 0.38
		sh.height = 1.0
		cs.shape = sh
		cs.position.y = 0.5
		body.add_child(cs)
		p.add_child(body)
		_rack.append({"tier": t, "holder": holder, "ring": ring, "ring2": ring2, "plinth": p, "label": lab, "cone": hm, "lamp": lamp, "head": head})

## "rarity" or "element": what the five plinths compare.
func set_rack_mode(mode: String) -> void:
	rack_mode = mode
	_refresh_rack()
	_show_banner("RACK // %s" % ("ELEMENTS" if mode == "element" else "RARITIES"))

func _refresh_rack() -> void:
	var cur := int(mgr.get("active_rarity"))
	var cur_el := str(mgr.get("active_element"))
	var els: PackedStringArray = mgr.get("weapon_elements")
	var elx := get_node_or_null("/root/Elements")
	for slot in _rack:
		var h: Node3D = slot["holder"]
		for c in h.get_children():
			c.queue_free()
		var i := int(slot["tier"])
		var t := i
		var el := cur_el
		var col: Color = mgr.call("rarity_color", i)
		var text := str(mgr.call("rarity_name", i)).to_upper()
		if rack_mode == "element" and i < els.size():
			t = cur
			el = els[i]
			col = elx.call("element_color", el) if elx != null else col
			text = el.to_upper()
		(slot["label"] as Label3D).text = text
		(slot["label"] as Label3D).modulate = col.lightened(0.15)
		(slot["ring"] as MeshInstance3D).material_override = Kit.glow(col, 2.4)
		(slot["ring2"] as MeshInstance3D).material_override = Kit.glow(col, 2.4)
		var lin := col.srgb_to_linear()
		(slot["cone"] as ShaderMaterial).set_shader_parameter("tint", Vector3(lin.r, lin.g, lin.b))
		(slot["lamp"] as OmniLight3D).light_color = col
		var picked := (i == cur) if rack_mode == "rarity" else (i < els.size() and els[i] == cur_el)
		(slot["plinth"] as Node3D).scale = Vector3.ONE * (1.06 if picked else 1.0)
		(slot["head"] as Label3D).text = "ELEMENT RACK  //  %s  //  G, H: RARITIES" % str(mgr.call("rarity_name", cur)).to_upper() \
			if rack_mode == "element" else "RARITY RACK  //  KEYS 1-5   H: ELEMENTS"
		if weapon_id == "":
			continue
		var m: Node3D = mgr.call("build_model", weapon_id, t, el)
		var bb := Kit.bounds(m)
		var pivot := Node3D.new()
		h.add_child(pivot)
		pivot.add_child(m)
		m.position = -bb.get_center()
		pivot.scale = Vector3.ONE * minf(1.15 / maxf(bb.get_longest_axis_size(), 0.05), 3.2)
		if bb.size.x > bb.size.y * 1.3: # guns: level, barrel out
			pivot.rotation.z = 0.0
		else:
			pivot.rotation.z = -0.35

func _holo() -> Shader:
	if _holo_shader == null:
		_holo_shader = Shader.new()
		_holo_shader.code = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform vec3 tint = vec3(1.0);
void fragment() {
	float y = UV.y; // 0 top, 1 bottom
	float scan = 0.55 + 0.45 * sin(UV.y * 90.0 - TIME * 4.0);
	ALBEDO = tint * pow(y, 2.2) * 0.42 * scan;
}
"""
	return _holo_shader

# ---------------------------------------------------------------- weapon card (HUD, bottom right)

func _build_card() -> void:
	var layer := CanvasLayer.new()
	layer.name = "WeaponCard"
	layer.layer = 7
	add_child(layer)
	_card = PanelContainer.new()
	_card.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_card.offset_left = -404.0
	_card.offset_right = -24.0
	_card.offset_top = -400.0
	_card.offset_bottom = -112.0
	_card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(box)
	for spec in [["sheet", 14, Color(0.55, 0.75, 0.9)], ["name", 26, Color(0.95, 1.0, 1.0)], ["rarity", 15, Color(1, 1, 1)], ["class", 15, Color(0.7, 0.9, 1.0)],
			["tier", 19, Color(1, 1, 1)], ["purpose", 15, Color(0.85, 0.92, 1.0)], ["style", 14, Color(0.7, 0.8, 0.9)],
			["stats", 14, Color(1.0, 0.85, 0.45)], ["element", 14, Color(0.8, 0.9, 1.0)], ["keys", 12, Color(0.5, 0.68, 0.82)]]:
		var l := Label.new()
		if project_font != null:
			l.add_theme_font_override("font", project_font)
		l.add_theme_font_size_override("font_size", int(spec[1]))
		l.add_theme_color_override("font_color", spec[2])
		l.add_theme_color_override("font_outline_color", Color(0.0, 0.03, 0.07))
		l.add_theme_constant_override("outline_size", 5)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(350.0, 0.0)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(l)
		_card_labels[str(spec[0])] = l

func _refresh_card() -> void:
	if _card == null:
		return
	var el := get_node_or_null("/root/Elements")
	var element := str(el.get("starting_weapon_element")) if el != null else "Fire"
	var ecol: Color = el.call("element_color", element) if el != null else accent
	var tcol := accent
	if weapon_id == "":
		_card_labels["sheet"].text = "GAME DEFAULT"
		_card_labels["name"].text = "LASER LIGHT BLADE"
		_card_labels["class"].text = "Plasma-edge blade  //  reach %.1f m" % blade_reach
		_card_labels["tier"].text = "NO KNOCKBACK (CURRENT GAME)"
		_card_labels["purpose"].text = "The weapon the cars use today, untouched."
		_card_labels["style"].text = ""
		_card_labels["stats"].text = "SWING %.2f s   DMG %.1f" % [blade_attack_cooldown, blade_damage]
	else:
		var d: Dictionary = mgr.call("get_archetype", weapon_id)
		var tier := str(d["tier"])
		tcol = mgr.call("tier_color", tier)
		var melee: bool = mgr.call("is_melee", weapon_id)
		_card_labels["sheet"].text = "SHEET %d  //  #%02d%s" % [int(d["sheet"]), int(d["number"]), "  (VARIANT)" if bool(d.get("variant", false)) else ""]
		_card_labels["name"].text = str(d["name"]).to_upper()
		_card_labels["class"].text = "%s  //  %s" % [str(d["weapon_class"]), str(d["range_label"])]
		var note := ""
		if weapon_id == "shotgun":
			note = " UP CLOSE, LOW AT RANGE"
		elif bool(d.get("pull", false)) or str(d.get("hitbox", "")) == "hybrid":
			note = " / PULL"
		_card_labels["tier"].text = "%s%s  (%.1f m)" % [str(mgr.call("tier_label", tier)), note,
			float(mgr.call("knockback_distance", tier)) * float(d.get("tier_scale", 1.0))]
		_card_labels["purpose"].text = str(d["purpose"])
		_card_labels["style"].text = str(d["style"])
		if melee:
			_card_labels["stats"].text = "REACH %.1f m   SWING %.2f s   DMG %.2f   OC %.1f" % [float(mgr.call("reach_of", weapon_id)),
				float(mgr.call("cooldown_of", weapon_id)), float(mgr.call("damage_of", weapon_id)), float(mgr.call("stamina_of", weapon_id))]
		else:
			_card_labels["stats"].text = "RANGE %.0f m   RATE %.2f s   DMG %.2f   OC %.1f%s" % [float(d.get("range", 0.0)),
				float(mgr.call("cooldown_of", weapon_id)), float(mgr.call("damage_of", weapon_id)), float(mgr.call("stamina_of", weapon_id)),
				"   BLAST %.1f m" % float(mgr.call("radius_of", weapon_id)) if d.has("radius") else ""]
	_card_labels["tier"].add_theme_color_override("font_color", tcol)
	if weapon_id == "":
		_card_labels["rarity"].text = ""
	else:
		var t := int(mgr.get("active_rarity"))
		_card_labels["name"].text = str(mgr.call("item_name", weapon_id, t, element)).to_upper()
		_card_labels["rarity"].text = "%s  //  DMG x%.2f   SPEED x%.2f  [1-5]" % [str(mgr.call("rarity_name", t)).to_upper(),
			float(mgr.call("rarity_damage", t)), float(mgr.call("rarity_speed", t))]
		_card_labels["rarity"].add_theme_color_override("font_color", (mgr.call("rarity_color", t) as Color).lightened(0.15))
	_card_labels["keys"].text = "Z / C weapon   1-5 rarity   G element   H rack   TAB sheet   T hitbox   R reset   B blade"
	_card_labels["element"].text = "ELEMENT: %s  [G]" % element.to_upper()
	_card_labels["keys"].text = _card_labels["keys"].text
	_card_labels["element"].add_theme_color_override("font_color", ecol.lightened(0.25))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.015, 0.035, 0.07, 0.86)
	sb.border_color = tcol
	sb.set_border_width_all(2)
	sb.border_width_left = 7
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(12)
	sb.content_margin_left = 18
	sb.shadow_color = Color(tcol.r, tcol.g, tcol.b, 0.25)
	sb.shadow_size = 10
	_card.add_theme_stylebox_override("panel", sb)

# ---------------------------------------------------------------- selecting / holding a weapon

## Equips an archetype ("" = back to the game's Laser Light Blade). Only this scene's copy of Space Nomad is touched.
func select_weapon(id: String) -> void:
	var elx := get_node_or_null("/root/Elements")
	if elx != null and mgr != null:
		mgr.set("active_element", str(elx.get("starting_weapon_element")))
	weapon_id = id if id == "" or bool(mgr.call("has_weapon", id)) else ""
	_tick_count = 0
	if _held != null and is_instance_valid(_held):
		_held.queue_free()
	_held = null
	if player != null:
		var mount := player.get("weapon_grip_mount") as Node3D
		var own := player.get("equipped_weapon_visual") as Node3D
		if own != null:
			own.visible = weapon_id == ""
		if mount != null and weapon_id != "":
			_held = mgr.call("build_model", weapon_id)
			_held.name = "ArchetypeWeapon"
			_held.scale = Vector3.ONE * maxf(held_weapon_scale, 0.05)
			mount.add_child(_held)
			mount.visible = true
			if bool(mgr.get("enable_weapon_light_strips")):
				var glow := OmniLight3D.new()
				glow.light_color = mgr.call("strip_color", weapon_id, 0)
				glow.light_energy = 0.7
				glow.omni_range = 1.4
				glow.position = Vector3(-0.05, 0.45, 0.0)
				_held.add_child(glow)
	if player != null:
		if holds == null:
			holds = HoldPoses.new()
			holds.name = "WeaponHoldPoses"
			add_child(holds)
			holds.call("setup", player)
		holds.call("set_weapon", weapon_id, _held)
	_overlay_key = ""
	_refresh_rack()
	_refresh_card()

## 0 Common .. 4 Legendary: the held weapon is rebuilt in that rarity and its stats change.
func set_rarity(t: int) -> void:
	mgr.set("active_rarity", clampi(t, 0, 4))
	select_weapon(weapon_id)
	_show_banner("%s  //  %s" % [str(mgr.call("rarity_name", t)).to_upper(), _card_labels["name"].text])

func cycle_weapon(step: int) -> void:
	var ids: Array = mgr.call("all_ids")
	var i := ids.find(weapon_id)
	select_weapon(ids[posmod(i + step, ids.size())] if i >= 0 else ids[0 if step > 0 else ids.size() - 1])
	_show_banner(_card_labels["name"].text)

func switch_sheet() -> void:
	var sheet := 2 if weapon_id == "" or bool(mgr.call("is_melee", weapon_id)) else 1
	var ids: Array = mgr.call("ids_for_sheet", sheet)
	select_weapon(ids[0])
	_show_banner("SHEET %d // %s" % [sheet, _card_labels["name"].text])

func cycle_element() -> void:
	var el := get_node_or_null("/root/Elements")
	if el == null:
		return
	var i := ELEMENT_CYCLE.find(str(el.get("starting_weapon_element")))
	el.set("starting_weapon_element", ELEMENT_CYCLE[(i + 1) % ELEMENT_CYCLE.size()])
	select_weapon(weapon_id) # rebuilds the held weapon and the rack in the new element
	_show_banner("ELEMENT // %s" % str(el.get("starting_weapon_element")).to_upper())

func reset_dummies(announce: bool = true) -> void:
	for e in dummies:
		if is_instance_valid(e):
			e.position = e.get("post")
			e.set("hp", dummy_hp)
	if announce:
		_show_banner("DRONES RESET")

func _unhandled_input(event: InputEvent) -> void:
	super._unhandled_input(event)
	if event is InputEventKey and event.pressed and not event.echo and player != null and not bool(player.get("inventory_open")):
		match (event as InputEventKey).physical_keycode:
			KEY_C: cycle_weapon(1)
			KEY_Z: cycle_weapon(-1)
			KEY_TAB: switch_sheet()
			KEY_G: cycle_element()
			KEY_R: reset_dummies()
			KEY_B: select_weapon("")
			KEY_H: set_rack_mode("element" if rack_mode == "rarity" else "rarity")
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5: set_rarity(int((event as InputEventKey).physical_keycode - KEY_1))
			KEY_T:
				show_hitbox_overlay = not show_hitbox_overlay
				_overlay_key = ""

# ---------------------------------------------------------------- attacking

func _try_slash() -> void:
	if weapon_id == "":
		super._try_slash() # the game's own Laser Light Blade, unchanged
		return
	if player == null or is_exiting:
		return
	if not bool(player.get("controls_enabled")) or bool(player.get("is_sitting")) or bool(player.get("inventory_open")):
		return
	var click_scheme := Engine.has_meta("infinity_train_control_scheme") and str(Engine.get_meta("infinity_train_control_scheme")) == "click"
	if DisplayServer.get_name() != "headless" and not click_scheme and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	attack_now()

## One attack with the selected archetype, if its cooldown allows. Returns true when the attack started.
func attack_now() -> bool:
	var now := Time.get_ticks_msec()
	if weapon_id == "" or player == null or now < next_slash_time_msec:
		return false
	player.call("face_camera_forward")
	var facing: Vector3 = player.call("get_facing_direction")
	var auto: bool = mgr.call("is_auto", weapon_id)
	var acting := now < int(player.get("action_clip_until_msec"))
	var play_clip := blade_anim_names.size() > 0 and not (auto and acting)
	var t: Dictionary = mgr.call("begin_attack", weapon_id, player, facing, play_clip)
	next_slash_time_msec = now + int(maxf(float(t["cooldown"]) * Elements.attack_cooldown_mult(), 0.03) * 1000.0)
	if play_clip:
		player.call("play_action_clip", StringName(blade_anim_names[combo_index % blade_anim_names.size()]), float(t["anim_speed"]))
	combo_index += 1
	_tick_count += 1
	if not auto or _tick_count % 4 == 1:
		BladeSfx.play_slash(self)
	var swing := int(t["swing"])
	var wind := float(t["windup"])
	var melee: bool = mgr.call("is_melee", weapon_id)
	var id := weapon_id
	if melee and bool(mgr.get("show_swing_trails")) and (not auto or _tick_count % 3 == 1):
		var d: Dictionary = mgr.call("get_archetype", id)
		var hb: Dictionary = mgr.call("hitbox_of", id, swing)
		if str(d["hitbox"]) == "hybrid" and not _target_within(float(hb["reach"]) + 0.4):
			hb = {"shape": "lane", "reach": float(hb["lane_reach"]), "width": float(hb["width"])} # nothing close: the chain flies out
		Fx.fx_swing(self, player.global_position + Vector3(0.0, 1.0, 0.0), facing, hb, mgr.call("trail_color", id),
			float(player.call("get_slash_arc_roll")), float(player.get("slash_direction")), clampf(wind + 0.16, 0.14, 0.6), bool(d.get("lash", false)))
	if wind <= 0.01:
		_resolve(id, swing)
	else:
		get_tree().create_timer(wind).timeout.connect(_resolve.bind(id, swing))
	return true

func _target_within(dist: float) -> bool:
	for n in get_tree().get_nodes_in_group("blade_target"):
		var t := n as Node3D
		if t != null and t.get("alive") != false and t.global_position.distance_to(player.global_position) <= dist:
			return true
	return false

func _resolve(id: String, swing: int) -> void:
	if player == null or not is_inside_tree() or is_exiting:
		return
	var facing: Vector3 = player.call("get_facing_direction")
	if bool(mgr.call("is_melee", id)):
		var origin := player.global_position + Vector3(0.0, 1.0, 0.0)
		var res: Dictionary = mgr.call("resolve_melee", id, self, player, origin, facing, swing)
		if not bool(res["hit_any"]) and not bool(mgr.call("is_auto", id)) \
				and BladeWall.try_bounce(self, player, origin, facing, minf(float(mgr.call("reach_of", id)), 3.0)):
			next_slash_time_msec = maxi(next_slash_time_msec, Time.get_ticks_msec() + int(BladeWall.bounce_lockout * 1000.0))
	else:
		mgr.call("fire", id, self, player, player.global_position + Vector3(0.0, 1.25, 0.0) + facing * 0.55, facing)
	_update_counter()

func _on_weapon_hit(_id: String, _target: Node3D, damage: float, info: Dictionary) -> void:
	if _hit_frame == Engine.get_process_frames() or hit_label == null:
		return
	_hit_frame = Engine.get_process_frames()
	if hit_tween != null and hit_tween.is_valid():
		hit_tween.kill()
	Elements.sync_hit_marker(hit_label)
	hit_label.text = "CRIT" if bool(info.get("crit", false)) else ("STUN" if damage <= 0.0 else "HIT")
	hit_label.modulate.a = 1.0
	hit_tween = create_tween()
	hit_tween.tween_property(hit_label, "modulate:a", 0.0, 0.3).set_delay(0.1)

# ---------------------------------------------------------------- knockback read-outs

func _on_knockback(enemy: Node3D, tier: String, _distance: float) -> void:
	if not show_knockback_markers or not is_instance_valid(enemy):
		return
	var id := enemy.get_instance_id()
	if _tracks.has(id):
		(_tracks[id] as Dictionary)["t"] = 0.0
		if tier == "big" or (tier == "medium" and str(_tracks[id]["tier"]) == "low"):
			(_tracks[id] as Dictionary)["tier"] = tier
		return
	_tracks[id] = {"node": enemy, "from": enemy.global_position, "tier": tier, "t": 0.0}

func _on_knockback_blocked(enemy: Node3D, by: String, at: Vector3) -> void:
	if not show_knockback_markers or not is_instance_valid(enemy):
		return
	Fx.fx_spark(self, at + Vector3(0.0, 1.0, 0.0), Color(1.0, 0.8, 0.4), 14, 3.5)
	_float_text(at + Vector3(0.0, 2.3, 0.0), "STOPPED BY WALL" if by == "wall" else "BLOCKED BY DRONE", Color(1.0, 0.8, 0.4), 40)

func _update_tracks(delta: float) -> void:
	for id in _tracks.keys():
		var tr: Dictionary = _tracks[id]
		tr["t"] = float(tr["t"]) + delta
		var e: Node3D = tr["node"] if is_instance_valid(tr["node"]) else null
		if e == null or not e.is_inside_tree():
			_tracks.erase(id)
			continue
		if float(tr["t"]) < 0.45 or bool(mgr.call("is_knocked_back", e)):
			continue
		_tracks.erase(id)
		var from: Vector3 = tr["from"]
		var to := e.global_position
		var moved := Vector2(to.x - from.x, to.z - from.z).length()
		if moved < 0.3:
			continue
		var tier := str(tr["tier"])
		var col: Color = mgr.call("tier_color", tier)
		_float_text(to + Vector3(0.0, 2.25, 0.0), "%s  %.1f m" % [str(mgr.call("tier_label", tier)), moved], col, 44)
		# Skid line on the floor from where it stood to where it stopped.
		var mid := (from + to) * 0.5
		var skid := Kit.box(self, Vector3(0.09, 0.012, moved), Vector3(mid.x, 0.02, mid.z), Kit.glow(col, 2.2))
		skid.rotation.y = atan2(to.x - from.x, to.z - from.z)
		var ring := Kit.tor(self, 0.42, 0.02, Vector3(from.x, 0.03, from.z), Kit.glow(col, 2.2))
		get_tree().create_timer(2.2).timeout.connect(skid.queue_free)
		get_tree().create_timer(2.2).timeout.connect(ring.queue_free)

func _float_text(pos: Vector3, text: String, col: Color, size: int) -> void:
	var l := _add_label3d(self, text, pos, col, size, 0.006)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.outline_size = 10
	l.outline_modulate = Color(0.0, 0.02, 0.05)
	var tw := l.create_tween()
	tw.tween_property(l, "position:y", pos.y + 0.6, 1.7)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.5).set_delay(1.2)
	tw.tween_callback(l.queue_free)

# ---------------------------------------------------------------- hitbox overlay

func _process_car(delta: float) -> void:
	_update_tracks(delta)
	for slot in _rack:
		var h: Node3D = slot["holder"]
		h.rotation.y += delta * rarity_rack_spin_speed
		h.position.y = 1.62 + sin(Time.get_ticks_msec() / 700.0 + float(slot["tier"])) * 0.04
	if weapon_id != "" and bool(mgr.call("is_auto", weapon_id)) and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_try_slash()
	_update_overlay()

func _update_overlay() -> void:
	var want := show_hitbox_overlay and weapon_id != "" and player != null
	if not want:
		if _overlay != null:
			_overlay.visible = false
		return
	var swing := int(mgr.call("swing_index", weapon_id))
	var key := "%s/%d/%.2f" % [weapon_id, swing % 2, float(mgr.get("weapon_reach_multiplier"))]
	if key != _overlay_key:
		_overlay_key = key
		if _overlay == null:
			_overlay = MeshInstance3D.new()
			_overlay.name = "HitboxOverlay"
			_overlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(_overlay)
		_overlay.mesh = _footprint(mgr.call("hitbox_of", weapon_id, swing), mgr.call("tier_color", str(mgr.call("tier_of", weapon_id))))
	_overlay.visible = true
	var facing: Vector3 = player.call("get_facing_direction")
	_overlay.global_position = player.global_position + Vector3(0.0, 0.035, 0.0)
	_overlay.rotation.y = atan2(-facing.x, -facing.z)

## Flat mesh of a hitbox footprint, pointing along -Z: arc sector, thrust lane, smash circle, or a range line with its blast.
func _footprint(hb: Dictionary, col: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var edge := SurfaceTool.new()
	edge.begin(Mesh.PRIMITIVE_TRIANGLES)
	var outline: Array = []
	match str(hb.get("shape", "arc")):
		"lane":
			var w := float(hb["width"]) * 0.5
			var r := float(hb["reach"])
			outline = [Vector2(-w, 0.0), Vector2(-w, -r), Vector2(w, -r), Vector2(w, 0.0)]
		"circle":
			var c := Vector2(0.0, -float(hb["offset"]))
			for i in 40:
				var a := TAU * float(i) / 40.0
				outline.append(c + Vector2(cos(a), sin(a)) * float(hb["radius"]))
		"range":
			var r2 := minf(float(hb["reach"]), 60.0)
			outline = [Vector2(-0.05, 0.0), Vector2(-0.05, -r2), Vector2(0.05, -r2), Vector2(0.05, 0.0)]
			if float(hb.get("radius", 0.0)) > 0.0:
				_fill(st, edge, _circle(Vector2(0.0, -r2), float(hb["radius"])))
			if float(hb.get("spread", 0.0)) > 0.0:
				var sp := deg_to_rad(float(hb["spread"]))
				outline = [Vector2.ZERO, Vector2(-sin(sp), -cos(sp)) * r2, Vector2(sin(sp), -cos(sp)) * r2]
		_:
			var half := deg_to_rad(float(hb.get("half_angle", 70.0)))
			var r3 := float(hb["reach"])
			outline.append(Vector2.ZERO)
			var steps := maxi(int(half * 16.0), 6)
			for i in steps + 1:
				var a2 := lerpf(-half, half, float(i) / float(steps))
				outline.append(Vector2(sin(a2), -cos(a2)) * r3)
			if hb.has("lane_reach"):
				var w2 := float(hb["width"]) * 0.5
				_fill(st, edge, [Vector2(-w2, -r3 * 0.9), Vector2(-w2, -float(hb["lane_reach"])), Vector2(w2, -float(hb["lane_reach"])), Vector2(w2, -r3 * 0.9)])
	_fill(st, edge, outline)
	var mesh := ArrayMesh.new()
	st.commit(mesh)
	edge.commit(mesh)
	mesh.surface_set_material(0, _overlay_mat(col, 0.08))
	mesh.surface_set_material(1, _overlay_mat(col, 0.7))
	return mesh

func _circle(c: Vector2, r: float) -> Array:
	var out: Array = []
	for i in 40:
		var a := TAU * float(i) / 40.0
		out.append(c + Vector2(cos(a), sin(a)) * r)
	return out

func _fill(st: SurfaceTool, edge: SurfaceTool, outline: Array) -> void:
	var n := outline.size()
	if n < 3:
		return
	var centre := Vector2.ZERO
	for p in outline:
		centre += p
	centre /= float(n)
	for i in n:
		var a: Vector2 = outline[i]
		var b: Vector2 = outline[(i + 1) % n]
		for v in [centre, a, b]:
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(v.x, 0.0, v.y))
		var d := (b - a).normalized()
		var w := Vector2(-d.y, d.x) * 0.03
		for v in [a - w, b - w, b + w, a - w, b + w, a + w]:
			edge.set_normal(Vector3.UP)
			edge.add_vertex(Vector3(v.x, 0.004, v.y))

func _overlay_mat(col: Color, alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(col.r, col.g, col.b, alpha)
	return m
