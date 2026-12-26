extends Node3D
## Kaiju Car: the city. A rain-soaked night district built in code: two avenues meeting at a scramble crossing,
## twenty-four towers that crumble (kaiju_building.gd), neon lettering, video billboards, an elevated rail line with
## a commuter train, a footbridge, street lamps, cars, police cars, tanks, helicopters, searchlights, a lattice
## broadcast tower and a skyline beyond.
## kaiju_car_1.gd calls build(); kaiju_boss.gd calls damage_ball / damage_ray / quake_at as the monster moves.

signal quake(strength: float, seconds: float)
## Falling masonry landed at `at`: the car hurts the player if they are inside `radius`.
signal crush(at: Vector3, radius: float, damage: float)

const Tools := preload("res://scripts/kaiju_mesh_tools.gd")
const Building := preload("res://scripts/kaiju_building.gd")
const Sounds := preload("res://scripts/kaiju_audio.gd")
const SH := "res://assets/kaiju_car/shaders/"

# ---------------------------------------------------------------- layout (metres)
const X_MAX := 90.0
const Z_SOUTH := 24.0
const Z_NORTH := -176.0
const ROAD_HALF := 14.0
const WALK_HALF := 20.0
const CROSS_Z := -80.0
const VIADUCT_Z := -28.0
const DECK_Y := 8.6
const RAIL_Y := 9.3
const BRIDGE_Z := -48.0
const ROWS: Array = [[3.0, 23.0], [-19.0, -1.0], [-59.0, -37.0], [-123.0, -101.0], [-148.0, -127.0], [-174.0, -152.0]]
const COLS: Array = [[20.6, 46.0], [52.0, 88.0]]
const TINTS: Array[Color] = [Color(0.3, 0.31, 0.33), Color(0.36, 0.34, 0.31), Color(0.22, 0.24, 0.28), Color(0.4, 0.4, 0.41),
	Color(0.27, 0.23, 0.21), Color(0.19, 0.21, 0.23), Color(0.33, 0.36, 0.38)]
const SIGN_UPRIGHT: PackedStringArray = ["居酒屋", "焼肉", "寿司", "薬局", "銀行", "映画館", "喫茶店", "電気街", "書店", "酒場", "温泉", "質屋", "花屋", "眼科", "歯科", "麻雀"]
const SIGN_BANNER: PackedStringArray = ["ラーメン", "カラオケ", "ホテル", "カフェ", "タクシー", "東京", "ゲーム", "すし", "やきとり", "コンビニ", "うどん", "そば", "パチンコ", "サウナ", "ビール", "たこ焼き"]

# ---------------------------------------------------------------- set before build()
var seed_value: int = 20261223
var fx: Node3D
var player: Node3D
var rain_enabled: bool = true
var rain_amount: int = 2600
var reflections_enabled: bool = true
var signs_enabled: bool = true
var helicopter_count: int = 3
var lightning_min_gap: float = 7.0
var lightning_max_gap: float = 16.0
var street_lamp_energy: float = 1.7
var sound_volume_db: float = -4.0
var building_slam_damage: float = 14.0
## How much each tremor loosens the towers near it (0 = footsteps never bring anything down).
var tremor_stress: float = 1.0
## Tremors add up in a tower; at this much its top floors break off.
var tower_stress_limit: float = 2.0
## The city is cut into eight sections: west and east of the avenue, in four bands from the south end to the north.
## These are the three lines (z) between the bands: the viaduct, the cross street, and a block north of it.
var section_lines: PackedFloat32Array = [-28.0, -80.0, -125.0]
## How much rubble a fallen tower leaves, and how a tower hit by the hyper beam breaks up (see kaiju_building.gd).
var rubble_amount: float = 1.5
var break_panel_width: float = 7.0
var break_throw_speed: float = 15.0
var break_keep_share: float = 0.65
## Font families tried for the Japanese lettering (the first one installed is used).
var sign_fonts: PackedStringArray = ["Yu Gothic UI", "Yu Gothic", "Meiryo", "MS Gothic", "Noto Sans CJK JP", "Noto Sans JP", "Hiragino Sans"]

# ---------------------------------------------------------------- built
var buildings: Array[Node3D] = []
## Things that can be flattened, toppled or dropped: {node, lo, hi, kind, body, done, light}.
var props: Array = []
var mats: Dictionary = {}
var env: Environment
var sun: DirectionalLight3D
## Where the tanks and the helicopters look (the boss keeps it on its chest).
var focus := Vector3(0.0, 20.0, -80.0)
var kaiju_spawn := Vector3(-60.0, 0.0, -80.0)

var _rng := RandomNumberGenerator.new()
var _sky_mat: ShaderMaterial
var _street_mat: ShaderMaterial
var _rain: GPUParticles3D
var _flash: float = 0.0
var _flash_shown: float = 0.0
var _flash_next: float = 5.0
var _flash_queue: Array = []
var _sun_base: float = 0.5
var _helis: Array = [] # {node, rotor, lamp, a, r, h, speed}
var _tanks: Array = [] # {node, turret, t}
var _search: Array = []
var _players: Array[AudioStreamPlayer] = []
var _streams: Dictionary = {}
var _rain_snd: AudioStreamPlayer
var _atlas_vp: SubViewport
var _car_meshes: Dictionary = {}
var _time: float = 0.0

# ================================================================= build

func build(world_env: WorldEnvironment, key_light: DirectionalLight3D) -> void:
	_rng.seed = seed_value
	_make_materials()
	_setup_environment(world_env, key_light)
	_build_ground()
	_build_blocks()
	_build_backdrop()
	_build_viaduct()
	_build_footbridge()
	_build_street()
	_build_vehicles()
	_build_tower()
	_build_searchlights()
	_build_helicopters()
	_build_weather()
	_build_sounds()

func _shader_mat(file: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SH + file)
	return m

func _make_materials() -> void:
	mats["wall"] = _shader_mat("kaiju_facade.gdshader")
	mats["solid"] = _shader_mat("kaiju_solid.gdshader")
	var sign_mat := _shader_mat("kaiju_sign.gdshader")
	mats["sign"] = sign_mat
	_street_mat = _shader_mat("kaiju_street.gdshader")
	_street_mat.set_shader_parameter("road_half", ROAD_HALF)
	_street_mat.set_shader_parameter("walk_half", WALK_HALF)
	_street_mat.set_shader_parameter("cross_z", CROSS_Z)
	_street_mat.set_shader_parameter("cross_road_half", ROAD_HALF)
	_street_mat.set_shader_parameter("cross_walk_half", WALK_HALF)
	mats["street"] = _street_mat
	var cone := _shader_mat("kaiju_cone.gdshader")
	mats["cone"] = cone
	if signs_enabled:
		_build_atlas()
		sign_mat.set_shader_parameter("atlas", _atlas_vp.get_texture())

## The lettering of every sign, drawn once into one texture: 16 upright cells on top, 16 banners below.
func _build_atlas() -> void:
	_atlas_vp = SubViewport.new()
	_atlas_vp.name = "SignLettering"
	_atlas_vp.size = Vector2i(2048, 1024)
	_atlas_vp.disable_3d = true
	_atlas_vp.transparent_bg = false
	_atlas_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_atlas_vp)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.size = Vector2(2048, 1024)
	_atlas_vp.add_child(bg)
	var font := SystemFont.new()
	font.font_names = sign_fonts
	font.font_weight = 700
	font.allow_system_fallback = true
	for i in 16:
		var word: String = SIGN_UPRIGHT[i % SIGN_UPRIGHT.size()]
		var chars := PackedStringArray()
		for c in word:
			chars.append(c)
		var l := Label.new()
		l.text = "\n".join(chars)
		l.position = Vector2(float(i) * 128.0, 0.0)
		l.size = Vector2(128.0, 512.0)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.add_theme_font_override("font", font)
		l.add_theme_font_size_override("font_size", 104 if chars.size() <= 3 else 92)
		l.add_theme_constant_override("line_spacing", -6 if chars.size() <= 3 else -14)
		l.add_theme_color_override("font_color", Color.WHITE)
		l.clip_text = true
		_atlas_vp.add_child(l)
	for j in 16:
		var word2: String = SIGN_BANNER[j % SIGN_BANNER.size()]
		var l2 := Label.new()
		l2.text = word2
		l2.position = Vector2(float(j % 4) * 512.0, 512.0 + float(j / 4) * 128.0)
		l2.size = Vector2(512.0, 128.0)
		l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l2.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l2.add_theme_font_override("font", font)
		l2.add_theme_font_size_override("font_size", 92 if word2.length() <= 4 else 76)
		l2.add_theme_color_override("font_color", Color.WHITE)
		l2.clip_text = true
		_atlas_vp.add_child(l2)

func _setup_environment(world_env: WorldEnvironment, key_light: DirectionalLight3D) -> void:
	sun = key_light
	if world_env != null:
		env = world_env.environment
	if env != null:
		_sky_mat = _shader_mat("kaiju_sky.gdshader")
		var sky := Sky.new()
		sky.sky_material = _sky_mat
		sky.radiance_size = Sky.RADIANCE_SIZE_64
		sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
		env.sky = sky
		env.background_mode = Environment.BG_SKY
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.3, 0.36, 0.5)
		env.ambient_light_energy = 0.62
		env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.tonemap_white = 6.0
		env.fog_enabled = true
		env.fog_light_color = Color(0.1, 0.12, 0.17)
		env.fog_density = 0.0032
		env.fog_sky_affect = 0.25
		env.fog_aerial_perspective = 0.3
		env.glow_enabled = true
		env.glow_intensity = 0.9
		env.glow_bloom = 0.08
		env.glow_strength = 1.05
		env.glow_hdr_threshold = 1.0
		env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
		env.ssr_enabled = reflections_enabled
		env.ssr_max_steps = 56
		env.ssr_fade_in = 0.12
		env.ssr_fade_out = 2.4
		env.ssr_depth_tolerance = 0.5
		env.adjustment_enabled = true
		env.adjustment_contrast = 1.06
		env.adjustment_saturation = 1.08
	if sun != null:
		sun.rotation_degrees = Vector3(-52.0, 148.0, 0.0)
		sun.light_color = Color(0.5, 0.62, 0.95)
		sun.light_energy = _sun_base
		sun.shadow_enabled = true
		sun.directional_shadow_max_distance = 260.0
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.shadow_bias = 0.12
		sun.shadow_normal_bias = 3.0
		sun.light_specular = 0.2

func _build_ground() -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(1100.0, 1100.0)
	var gmi := MeshInstance3D.new()
	gmi.name = "Streets"
	gmi.mesh = pm
	gmi.material_override = _street_mat
	gmi.position = Vector3(0.0, 0.0, -76.0)
	add_child(gmi)
	var sb := StaticBody3D.new()
	sb.name = "Ground"
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(600.0, 2.0, 600.0)
	cs.shape = bs
	cs.position = Vector3(0.0, -1.0, -76.0)
	sb.add_child(cs)
	add_child(sb)
	# the fight stays inside these four unseen walls
	var walls := [[Vector3(X_MAX + 1.0, 30.0, -76.0), Vector3(2.0, 60.0, 204.0)], [Vector3(-X_MAX - 1.0, 30.0, -76.0), Vector3(2.0, 60.0, 204.0)],
		[Vector3(0.0, 30.0, Z_SOUTH + 1.0), Vector3(184.0, 60.0, 2.0)], [Vector3(0.0, 30.0, Z_NORTH - 1.0), Vector3(184.0, 60.0, 2.0)]]
	for wdef: Array in walls:
		var w := StaticBody3D.new()
		w.name = "CityLimit"
		var wc := CollisionShape3D.new()
		var ws := BoxShape3D.new()
		ws.size = wdef[1]
		wc.shape = ws
		w.add_child(wc)
		w.position = wdef[0]
		add_child(w)

func _build_blocks() -> void:
	var idx := 0
	for side: float in [-1.0, 1.0]:
		for ri in ROWS.size():
			for ci in COLS.size():
				var z0: float = ROWS[ri][0]
				var z1: float = ROWS[ri][1]
				var x0: float = COLS[ci][0]
				var x1: float = COLS[ci][1]
				var in_x := _rng.randf_range(0.2, 1.2)
				var in_z := _rng.randf_range(0.2, 1.0)
				var b: Node3D = Building.new()
				b.name = "Tower%02d" % idx
				var segs := (2 + _rng.randi() % 3) if ci == 0 else (3 + _rng.randi() % 4)
				b.set("size", Vector3(x1 - x0 - in_x * 2.0, float(segs) * 14.4, z1 - z0 - in_z * 2.0))
				b.set("tint", TINTS[_rng.randi() % TINTS.size()])
				b.set("style", [0.0, 0.5, 1.0][_rng.randi() % 3])
				b.set("seed_value", seed_value + idx * 131)
				b.set("crown", _rng.randf() < 0.4 and segs >= 3)
				var faces: Array = []
				if ci == 0:
					faces.append(1 if side > 0.0 else 0)
				if ri == 2:
					faces.append(3)
				elif ri == 3:
					faces.append(2)
				b.set("street_faces", faces)
				if ci == 0 and (ri == 2 or ri == 3) and segs >= 3:
					b.set("video_face", 3 if ri == 2 else 2)
				if _rng.randf() < 0.45:
					b.set("roof_board_face", (1 if side > 0.0 else 0) if _rng.randf() < 0.6 else (3 if ri <= 2 else 2))
				b.set("mats", mats)
				b.set("fx", fx)
				b.set("slam_damage", building_slam_damage)
				b.set("stress_limit", tower_stress_limit)
				b.set("signs_enabled", signs_enabled)
				b.set("rubble_amount", rubble_amount)
				b.set("break_panel_width", break_panel_width)
				b.set("break_throw_speed", break_throw_speed)
				b.set("break_keep_share", break_keep_share)
				b.position = Vector3(side * (x0 + x1) * 0.5, 0.0, (z0 + z1) * 0.5)
				b.set("section", section_of(b.position))
				add_child(b)
				b.connect("crumbled", _on_building_crumbled)
				b.connect("slammed", _on_building_slammed)
				buildings.append(b)
				idx += 1

## The skyline beyond the fight: towers that only stand there and glow.
func _build_backdrop() -> void:
	var geo := Tools.Geo.new()
	var spots: Array = []
	for k in 13:
		var z := lerpf(60.0, -230.0, float(k) / 12.0)
		for side: float in [-1.0, 1.0]:
			if absf(z - CROSS_Z) < 24.0:
				continue
			spots.append(Vector3(side * _rng.randf_range(108.0, 126.0), 0.0, z + _rng.randf_range(-4.0, 4.0)))
			spots.append(Vector3(side * _rng.randf_range(150.0, 200.0), 1.0, z + _rng.randf_range(-8.0, 8.0)))
	for k in 9:
		var x := lerpf(-170.0, 170.0, float(k) / 8.0)
		if absf(x) > 26.0:
			spots.append(Vector3(x, 0.0, _rng.randf_range(-200.0, -214.0)))
			spots.append(Vector3(x + _rng.randf_range(-9.0, 9.0), 0.0, _rng.randf_range(46.0, 60.0)))
		spots.append(Vector3(x + 11.0, 1.0, _rng.randf_range(-250.0, -290.0)))
		spots.append(Vector3(x - 7.0, 1.0, _rng.randf_range(84.0, 110.0)))
	# towers flanking the avenues where they leave the district
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			spots.append(Vector3(sx * 34.0, 0.0, (Z_SOUTH + 20.0) if sz > 0.0 else (Z_NORTH - 18.0)))
			spots.append(Vector3(sx * 112.0, 0.0, CROSS_Z + sz * 36.0))
	for s: Vector3 in spots:
		var far := s.y > 0.5
		var w := _rng.randf_range(18.0, 30.0) * (1.25 if far else 1.0)
		var d := _rng.randf_range(18.0, 28.0) * (1.25 if far else 1.0)
		var h := _rng.randf_range(46.0, 96.0) * (1.6 if far else 1.0)
		var tint := TINTS[_rng.randi() % TINTS.size()]
		var style: float = [0.0, 0.5, 1.0][_rng.randi() % 3]
		var seed01 := _rng.randf()
		var c := Vector3(s.x, h * 0.5, s.z)
		geo.box("wall", Transform3D(Basis.IDENTITY, c), Vector3(w, h, d), Color(tint.r, tint.g, tint.b, style), 51, Vector2(seed01, 0.0))
		geo.box("wall", Transform3D(Basis.IDENTITY, c), Vector3(w, h, d), Color(tint.r * 0.7, tint.g * 0.7, tint.b * 0.7, style), 4, Vector2(seed01, 1.0))
		if _rng.randf() < 0.5:
			var h2 := _rng.randf_range(8.0, 26.0)
			geo.box("wall", Transform3D(Basis.IDENTITY, Vector3(s.x, h + h2 * 0.5, s.z)), Vector3(w * 0.6, h2, d * 0.6), Color(tint.r, tint.g, tint.b, style), 51, Vector2(seed01, 0.0), Vector2(0.0, h))
			geo.box("wall", Transform3D(Basis.IDENTITY, Vector3(s.x, h + h2 * 0.5, s.z)), Vector3(w * 0.6, h2, d * 0.6), Color(tint.r * 0.7, tint.g * 0.7, tint.b * 0.7, style), 4, Vector2(seed01, 1.0))
			h += h2
		if _rng.randf() < 0.6:
			geo.tube("solid", Vector3(s.x, h, s.z), Vector3(s.x, h + _rng.randf_range(8.0, 22.0), s.z), 0.3, 0.08, Color(0.4, 0.4, 0.42, 0.5), 5)
		for sx2: float in [-1.0, 1.0]:
			geo.ball("solid", Transform3D(Basis.IDENTITY, Vector3(s.x + sx2 * w * 0.3, h + 0.5, s.z + sx2 * d * 0.3)), Vector3(0.4, 0.4, 0.4), Color(1.0, 0.08, 0.05, 0.3), 6, 4, Vector2(10.0 + _rng.randf(), 0.0))
	var mi := MeshInstance3D.new()
	mi.name = "Skyline"
	mi.mesh = geo.merged(mats)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

# ---------------------------------------------------------------- props

func _add_prop(node: Node3D, lo: Vector3, hi: Vector3, kind: String, body: Node = null, light: Light3D = null) -> Dictionary:
	var p := {"node": node, "lo": lo, "hi": hi, "kind": kind, "body": body, "done": false, "light": light}
	props.append(p)
	return p

func _box_body(parent: Node3D, centre: Vector3, size: Vector3, basis: Basis = Basis.IDENTITY) -> StaticBody3D:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	sb.add_child(cs)
	sb.transform = Transform3D(basis, centre)
	parent.add_child(sb)
	return sb

func _mesh_node(geo: Tools.Geo, node_name: String, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = geo.merged(mats)
	(parent if parent != null else self).add_child(mi)
	return mi

## The elevated line: concrete piers, steel girders, ballast, rails, catenary, and the train stopped on it.
func _build_viaduct() -> void:
	var conc := Color(0.3, 0.3, 0.31, 0.75)
	var steel := Color(0.1, 0.12, 0.13, 0.5)
	var rail := Color(0.32, 0.3, 0.28, 0.3)
	var piers := [-87.0, -69.0, -51.0, -33.0, -15.0, 15.0, 33.0, 51.0, 69.0, 87.0]
	var pgeo := Tools.Geo.new()
	for px: float in piers:
		# a hammerhead pier
		pgeo.box("solid", Transform3D(Basis.IDENTITY, Vector3(px, (DECK_Y - 1.9) * 0.5, VIADUCT_Z)), Vector3(1.7, DECK_Y - 1.9, 3.2), conc, 51, Vector2(0.0, 0.0))
		var cap := PackedVector2Array([Vector2(-4.9, 0.0), Vector2(-1.6, -1.5), Vector2(1.6, -1.5), Vector2(4.9, 0.0), Vector2(4.9, 0.6), Vector2(-4.9, 0.6)])
		pgeo.prism("solid", cap, Transform3D(Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT), Vector3(px + 0.95, DECK_Y - 2.5, VIADUCT_Z)), 1.9, conc)
		_box_body(self, Vector3(px, (DECK_Y - 1.9) * 0.5, VIADUCT_Z), Vector3(1.7, DECK_Y - 1.9, 3.2))
		# catenary gantry
		for sz: float in [-1.0, 1.0]:
			pgeo.beam("solid", Vector3(px, DECK_Y, VIADUCT_Z + sz * 4.45), Vector3(px, DECK_Y + 7.2, VIADUCT_Z + sz * 4.45), 0.26, steel, Vector3.RIGHT, Vector2(0.0, 0.8))
		for yy: float in [6.3, 7.1]:
			pgeo.beam("solid", Vector3(px, DECK_Y + yy, VIADUCT_Z - 4.45), Vector3(px, DECK_Y + yy, VIADUCT_Z + 4.45), 0.14, steel, Vector3.UP, Vector2(0.0, 0.8))
		for k in 8:
			var za := VIADUCT_Z - 4.45 + float(k) * 1.1125
			pgeo.beam("solid", Vector3(px, DECK_Y + (6.3 if k % 2 == 0 else 7.1), za), Vector3(px, DECK_Y + (7.1 if k % 2 == 0 else 6.3), za + 1.1125), 0.08, steel, Vector3.RIGHT, Vector2(0.0, 0.8))
		for tz: float in [-2.25, 2.25]:
			pgeo.tube("solid", Vector3(px, DECK_Y + 6.3, VIADUCT_Z + tz), Vector3(px, DECK_Y + 5.75, VIADUCT_Z + tz), 0.07, 0.07, Color(0.5, 0.2, 0.12, 0.4), 6)
	_mesh_node(pgeo, "ViaductPiers")
	for k in piers.size() + 1:
		var xa: float = -X_MAX - 30.0 if k == 0 else piers[k - 1]
		var xb: float = X_MAX + 30.0 if k == piers.size() else piers[k]
		var geo := Tools.Geo.new()
		var ln := xb - xa
		var mid := (xa + xb) * 0.5
		var hub := Node3D.new()
		hub.name = "Span%d" % k
		hub.position = Vector3(mid, 0.0, VIADUCT_Z)
		add_child(hub)
		for gz: float in [-3.3, -1.1, 1.1, 3.3]:
			geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(0, DECK_Y - 0.75, gz)), Vector3(ln - 0.1, 1.3, 0.36), steel, 63, Vector2(0.0, 0.85))
		var stiff := int(ln / 3.0)
		for s in stiff + 1:
			var xs := lerpf(-ln * 0.5 + 0.2, ln * 0.5 - 0.2, float(s) / float(stiff))
			for sz2: float in [-3.5, 3.5]:
				geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(xs, DECK_Y - 0.75, sz2)), Vector3(0.1, 1.24, 0.1), steel, 63, Vector2(0.0, 0.85))
		geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(0, DECK_Y + 0.1, 0)), Vector3(ln - 0.06, 0.42, 9.6), conc, 63)
		geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(0, DECK_Y + 0.42, 0)), Vector3(ln - 0.06, 0.22, 7.6), Color(0.12, 0.11, 0.1, 0.95), 63)
		for sz3: float in [-1.0, 1.0]:
			geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(0, DECK_Y + 0.85, sz3 * 4.68)), Vector3(ln - 0.06, 1.1, 0.24), conc, 63)
			geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(0, DECK_Y + 1.46, sz3 * 4.68)), Vector3(ln - 0.06, 0.12, 0.36), conc, 63)
			geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(0, DECK_Y + 0.5, sz3 * 4.2)), Vector3(ln - 0.06, 0.2, 0.5), Color(0.24, 0.24, 0.25, 0.8), 63)
		for tz2: float in [-2.25, 2.25]:
			var ns := int(ln / 0.65)
			for s2 in ns:
				geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(-ln * 0.5 + (float(s2) + 0.5) * ln / float(ns), DECK_Y + 0.58, tz2)), Vector3(0.24, 0.12, 2.4), Color(0.2, 0.18, 0.16, 0.9), 63)
			for rz: float in [-0.72, 0.72]:
				geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(0, DECK_Y + 0.7, tz2 + rz)), Vector3(ln - 0.04, 0.15, 0.07), rail, 63, Vector2(0.0, 0.9))
			# contact wire and its messenger, sagging between the gantries
			var prev := Vector3(-ln * 0.5, DECK_Y + 6.25, tz2)
			for s3 in range(1, 7):
				var u := float(s3) / 6.0
				var nxt := Vector3(lerpf(-ln * 0.5, ln * 0.5, u), DECK_Y + 6.25 - 0.4 * sin(u * PI), tz2)
				geo.tube("solid", prev, nxt, 0.025, 0.025, Color(0.05, 0.05, 0.05, 0.5), 4)
				prev = nxt
			geo.tube("solid", Vector3(-ln * 0.5, DECK_Y + 5.72, tz2), Vector3(ln * 0.5, DECK_Y + 5.72, tz2), 0.02, 0.02, Color(0.3, 0.16, 0.08, 0.4), 4)
			for s4 in 5:
				var u2 := (float(s4) + 0.5) / 5.0
				geo.tube("solid", Vector3(lerpf(-ln * 0.5, ln * 0.5, u2), DECK_Y + 6.25 - 0.4 * sin(u2 * PI), tz2), Vector3(lerpf(-ln * 0.5, ln * 0.5, u2), DECK_Y + 5.72, tz2), 0.012, 0.012, Color(0.05, 0.05, 0.05, 0.5), 3)
		_mesh_node(geo, "Mesh", hub)
		_add_prop(hub, Vector3(xa, DECK_Y - 1.6, VIADUCT_Z - 4.9), Vector3(xb, DECK_Y + 7.4, VIADUCT_Z + 4.9), "span")
	_build_train()

func _build_train() -> void:
	var silver := Color(0.55, 0.57, 0.6, 0.32)
	var band := Color(0.05, 0.42, 0.36, 0.4)
	var dark := Color(0.03, 0.035, 0.04, 0.3)
	var car_len := 19.4
	var tz := VIADUCT_Z + 2.25
	for k in 4:
		var geo := Tools.Geo.new()
		var hub := Node3D.new()
		hub.name = "TrainCar%d" % k
		var cx := 31.5 + float(k) * (car_len + 0.6)
		hub.position = Vector3(cx, RAIL_Y, tz)
		add_child(hub)
		var body_y := 0.95
		var bh := 2.75
		var bw := 2.9
		# body shell with a rounded roof
		geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(0, body_y + bh * 0.5, 0)), Vector3(car_len, bh, bw), silver, 63, Vector2(0.0, 0.85))
		var roof := PackedVector2Array([Vector2(-bw * 0.5, 0), Vector2(bw * 0.5, 0), Vector2(bw * 0.42, 0.3), Vector2(bw * 0.2, 0.44), Vector2(-bw * 0.2, 0.44), Vector2(-bw * 0.42, 0.3)])
		geo.prism("solid", roof, Transform3D(Basis(Vector3.BACK, Vector3.UP, Vector3.RIGHT), Vector3(-car_len * 0.5, body_y + bh, 0)), car_len, Color(0.4, 0.42, 0.45, 0.4), Vector2(0.0, 0.8))
		for sz: float in [-1.0, 1.0]:
			var zf := sz * (bw * 0.5 + 0.012)
			geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(0, body_y + 0.62, zf)), Vector3(car_len - 0.1, 0.26, 0.02), band, 63, Vector2(0.0, 0.6))
			geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(0, body_y + bh - 0.2, zf)), Vector3(car_len - 0.1, 0.12, 0.02), band, 63, Vector2(0.0, 0.6))
			# windows lit from inside, four pairs of doors
			for wn in 5:
				var wx := -car_len * 0.5 + 2.6 + float(wn) * 3.55
				geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(wx, body_y + 1.68, zf)), Vector3(2.1, 0.92, 0.03), Color(1.0, 0.93, 0.74, 0.2), 63, Vector2(1.5, 0.0))
				geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(wx, body_y + 1.68, zf + sz * 0.01)), Vector3(0.06, 0.92, 0.03), dark, 63)
			for dn in 4:
				var dx := -car_len * 0.5 + 4.38 + float(dn) * 3.55
				geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(dx, body_y + 1.2, zf)), Vector3(1.3, 2.05, 0.025), Color(0.47, 0.49, 0.52, 0.3), 63, Vector2(0.0, 0.85))
				for dd: float in [-0.33, 0.33]:
					geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(dx + dd, body_y + 1.7, zf + sz * 0.012)), Vector3(0.42, 0.7, 0.03), Color(1.0, 0.93, 0.74, 0.2), 63, Vector2(1.2, 0.0))
		# under-floor gear and bogies
		geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(0, body_y - 0.28, 0)), Vector3(car_len * 0.5, 0.5, 2.3), dark, 63)
		for bx: float in [-6.6, 6.6]:
			geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(bx, 0.48, 0)), Vector3(3.2, 0.36, 2.1), dark, 63, Vector2(0.0, 0.6))
			for wx2: float in [-1.05, 1.05]:
				for wz: float in [-0.72, 0.72]:
					geo.tube("solid", Vector3(bx + wx2, 0.43, wz - 0.06), Vector3(bx + wx2, 0.43, wz + 0.06), 0.43, 0.43, Color(0.14, 0.13, 0.12, 0.4), 12, 3, Vector2(0.0, 0.8))
		# roof units, and a pantograph on the second car
		for ux: float in [-4.5, 4.5]:
			geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(ux, body_y + bh + 0.6, 0)), Vector3(3.6, 0.34, 1.9), Color(0.3, 0.31, 0.33, 0.5), 63)
		if k == 1:
			var py := body_y + bh + 0.5
			geo.beam("solid", Vector3(-0.9, py, 0), Vector3(0.3, py + 0.9, 0), 0.07, dark, Vector3.BACK)
			geo.beam("solid", Vector3(0.3, py + 0.9, 0), Vector3(-0.6, py + 1.72, 0), 0.07, dark, Vector3.BACK)
			geo.beam("solid", Vector3(-0.6, py + 1.75, -0.9), Vector3(-0.6, py + 1.75, 0.9), 0.07, dark, Vector3.RIGHT)
		if k == 0:
			# the cab end: windscreen, head lamps, destination board
			var fx0 := -car_len * 0.5 - 0.012
			geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(fx0, body_y + 1.75, 0)), Vector3(0.03, 1.05, bw - 0.5), dark, 63, Vector2(0.0, 0.6))
			geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(fx0 - 0.01, body_y + 2.48, 0)), Vector3(0.03, 0.26, 1.2), Color(1.0, 0.55, 0.1, 0.3), 63, Vector2(2.6, 0.0))
			geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(fx0, body_y + 0.62, 0)), Vector3(0.03, 0.3, bw), band, 63)
			for hz: float in [-1.0, 1.0]:
				geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(fx0 - 0.01, body_y + 0.98, hz * 1.05)), Vector3(0.04, 0.16, 0.32), Color(1.0, 0.97, 0.88, 0.2), 63, Vector2(6.0, 0.0))
		_mesh_node(geo, "Mesh", hub)
		_add_prop(hub, Vector3(cx - car_len * 0.5, RAIL_Y, tz - 1.6), Vector3(cx + car_len * 0.5, RAIL_Y + 4.4, tz + 1.6), "train")
	var head := SpotLight3D.new()
	head.name = "TrainHeadLamp"
	head.light_color = Color(1.0, 0.95, 0.85)
	head.light_energy = 6.0
	head.spot_range = 46.0
	head.spot_angle = 24.0
	head.shadow_enabled = false
	head.position = Vector3(31.5 - car_len * 0.5 - 0.4, RAIL_Y + 2.0, tz)
	head.rotation_degrees = Vector3(-6.0, 90.0, 0.0)
	add_child(head)

func _build_footbridge() -> void:
	var geo := Tools.Geo.new()
	var hub := Node3D.new()
	hub.name = "Footbridge"
	hub.position = Vector3(0.0, 0.0, BRIDGE_Z)
	add_child(hub)
	var steel := Color(0.16, 0.2, 0.22, 0.5)
	var deck_y := 5.6
	var half := 17.6
	var paint := Color(0.5, 0.52, 0.5, 0.6)
	geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(0, deck_y - 0.2, 0)), Vector3(half * 2.0, 0.4, 3.4), paint, 63)
	for sz: float in [-1.0, 1.0]:
		geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(0, deck_y - 0.55, sz * 1.6)), Vector3(half * 2.0, 0.9, 0.22), steel, 63, Vector2(0.0, 0.8))
		geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(0, deck_y + 1.15, sz * 1.62)), Vector3(half * 2.0, 0.08, 0.1), steel, 63, Vector2(0.0, 0.8))
		var posts := 24
		for k in posts + 1:
			var x := lerpf(-half, half, float(k) / float(posts))
			geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(x, deck_y + 0.58, sz * 1.62)), Vector3(0.06, 1.14, 0.06), steel, 63, Vector2(0.0, 0.8))
		geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(0, deck_y + 0.62, sz * 1.64)), Vector3(half * 2.0, 0.8, 0.02), Color(0.3, 0.38, 0.42, 0.15), 63, Vector2(0.0, 0.3))
	var bodies := Node3D.new()
	bodies.name = "Bodies"
	hub.add_child(bodies)
	_box_body(bodies, Vector3(0, deck_y - 0.2, 0), Vector3(half * 2.0, 0.4, 3.4))
	for sx: float in [-1.0, 1.0]:
		for pz: float in [-1.2, 1.2]:
			geo.tube("solid", Vector3(sx * 15.2, 0, pz), Vector3(sx * 15.2, deck_y - 0.4, pz), 0.3, 0.26, steel, 10, 0, Vector2(0.0, 0.7))
		_box_body(bodies, Vector3(sx * 15.2, deck_y * 0.5, 0), Vector3(0.7, deck_y, 3.0))
		# stairs down the pavement, toward the south
		var run := 10.5
		var steps := 30
		var x0 := sx * 17.0
		for s in steps:
			var u := float(s) / float(steps)
			var sy := deck_y * (1.0 - u) - deck_y / float(steps)
			geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(x0, sy + 0.09, 1.7 + (u + 0.5 / float(steps)) * run)), Vector3(2.4, 0.18, run / float(steps) + 0.02), paint, 63)
		for rx: float in [-1.2, 1.2]:
			geo.beam("solid", Vector3(x0 + rx, deck_y - 0.3, 1.7), Vector3(x0 + rx, -0.1, 1.7 + run), 0.2, steel, Vector3.UP, Vector2(0.0, 0.8), 0.5)
			geo.beam("solid", Vector3(x0 + rx, deck_y + 1.1, 1.7), Vector3(x0 + rx, 1.1, 1.7 + run), 0.07, steel, Vector3.UP, Vector2(0.0, 0.8))
			for k2 in 8:
				var u3 := float(k2) / 7.0
				geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(x0 + rx, deck_y * (1.0 - u3) + 0.5, 1.7 + u3 * run)), Vector3(0.05, 1.2, 0.05), steel, 63, Vector2(0.0, 0.8))
		var slope := atan2(deck_y, run)
		var ramp_len := sqrt(deck_y * deck_y + run * run)
		_box_body(bodies, Vector3(x0, deck_y * 0.5 - 0.12, 1.7 + run * 0.5), Vector3(2.4, 0.3, ramp_len), Basis(Vector3.RIGHT, slope))
		geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(x0, deck_y - 0.2, 0)), Vector3(2.6, 0.4, 3.4), paint, 63)
		_box_body(bodies, Vector3(x0, deck_y - 0.2, 0), Vector3(2.6, 0.4, 3.4))
	_mesh_node(geo, "Mesh", hub)
	_add_prop(hub, Vector3(-half - 1.5, 0.0, BRIDGE_Z - 1.8), Vector3(half + 1.5, deck_y + 1.3, BRIDGE_Z + 12.4), "bridge", bodies)

## Street lamps, traffic signals, barricades.
func _build_street() -> void:
	var steel := Color(0.1, 0.11, 0.12, 0.45)
	var warm := Color(1.0, 0.72, 0.38, 0.3)
	var lamp_z: Array = [16.0, -8.0, -40.0, -112.0, -138.0, -164.0]
	var lamp_x: Array = [-70.0, -44.0, 44.0, 70.0]
	var spots: Array = []
	for z: float in lamp_z:
		for sx: float in [-1.0, 1.0]:
			spots.append([Vector3(sx * 15.4, 0, z), Vector3(-sx, 0, 0)])
	for x: float in lamp_x:
		for sz: float in [-1.0, 1.0]:
			spots.append([Vector3(x, 0, CROSS_Z + sz * 15.4), Vector3(0, 0, -sz)])
	var n := 0
	for sp: Array in spots:
		var base: Vector3 = sp[0]
		var inward: Vector3 = sp[1]
		var geo := Tools.Geo.new()
		var hub := Node3D.new()
		hub.name = "Lamp%02d" % n
		hub.position = base
		add_child(hub)
		geo.tube("solid", Vector3.ZERO, Vector3(0, 0.9, 0), 0.2, 0.13, steel, 8, 0, Vector2(0.0, 0.8))
		geo.tube("solid", Vector3(0, 0.9, 0), Vector3(0, 8.6, 0), 0.13, 0.09, steel, 8, 0, Vector2(0.0, 0.8))
		var prev := Vector3(0, 8.6, 0)
		for k in range(1, 6):
			var a := float(k) / 5.0 * 1.35
			var nxt := Vector3(0, 8.6, 0) + inward * (sin(a) * 2.4) + Vector3(0, (1.0 - cos(a)) * 1.0, 0) + Vector3(0, sin(a) * 0.5, 0)
			geo.tube("solid", prev, nxt, 0.075, 0.07, steel, 6, 0, Vector2(0.0, 0.8))
			prev = nxt
		var bas := Basis(inward.cross(Vector3.UP).normalized(), Vector3.UP, inward)
		geo.box("solid", Transform3D(bas, prev + inward * 0.55 - Vector3(0, 0.05, 0)), Vector3(0.5, 0.16, 1.3), steel, 63, Vector2(0.0, 0.7))
		geo.box("solid", Transform3D(bas, prev + inward * 0.55 - Vector3(0, 0.15, 0)), Vector3(0.36, 0.05, 1.05), warm, 63, Vector2(7.0, 0.0))
		_mesh_node(geo, "Mesh", hub)
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.72, 0.42)
		l.light_energy = street_lamp_energy
		l.omni_range = 19.0
		l.omni_attenuation = 1.3
		l.shadow_enabled = false
		l.position = prev + inward * 0.55 - Vector3(0, 0.9, 0)
		hub.add_child(l)
		_add_prop(hub, base + Vector3(-0.5, 0, -0.5), base + Vector3(0.5, 9.5, 0.5), "lamp", null, l)
		n += 1
	# traffic signals on the four corners of the crossing
	for sx2: float in [-1.0, 1.0]:
		for sz2: float in [-1.0, 1.0]:
			var geo2 := Tools.Geo.new()
			var hub2 := Node3D.new()
			hub2.name = "Signal"
			hub2.position = Vector3(sx2 * 15.0, 0, CROSS_Z + sz2 * 15.0)
			add_child(hub2)
			geo2.tube("solid", Vector3.ZERO, Vector3(0, 6.4, 0), 0.15, 0.11, steel, 8, 0, Vector2(0.0, 0.8))
			geo2.tube("solid", Vector3(0, 6.2, 0), Vector3(-sx2 * 6.0, 6.5, 0), 0.08, 0.07, steel, 6, 0, Vector2(0.0, 0.8))
			geo2.box("solid", Transform3D(Basis.IDENTITY, Vector3(-sx2 * 5.0, 6.15, 0)), Vector3(1.5, 0.5, 0.34), Color(0.03, 0.03, 0.03, 0.5), 63)
			for li in 3:
				var on := li == 0
				var lc := [Color(1.0, 0.1, 0.08, 0.3), Color(1.0, 0.7, 0.1, 0.3), Color(0.1, 1.0, 0.6, 0.3)][li] as Color
				for fz: float in [-1.0, 1.0]:
					geo2.tube("solid", Vector3(-sx2 * 5.0 + (float(li) - 1.0) * 0.45, 6.15, fz * 0.17), Vector3(-sx2 * 5.0 + (float(li) - 1.0) * 0.45, 6.15, fz * 0.19), 0.16, 0.16,
						lc if on else Color(lc.r * 0.08, lc.g * 0.08, lc.b * 0.08, 0.3), 10, 3, Vector2(6.0 if on else 0.0, 0.0))
			# a street name plate and a walk signal
			geo2.box("solid", Transform3D(Basis.IDENTITY, Vector3(-sx2 * 2.4, 6.0, 0)), Vector3(1.6, 0.42, 0.05), Color(0.05, 0.2, 0.6, 0.4), 63, Vector2(0.5, 0.0))
			geo2.box("solid", Transform3D(Basis.IDENTITY, Vector3(0.0, 3.0, sz2 * -0.22)), Vector3(0.36, 0.72, 0.22), Color(0.03, 0.03, 0.03, 0.5), 63)
			geo2.box("solid", Transform3D(Basis.IDENTITY, Vector3(0.0, 3.17, sz2 * -0.335)), Vector3(0.24, 0.24, 0.02), Color(1.0, 0.12, 0.08, 0.3), 63, Vector2(5.0, 0.0))
			_mesh_node(geo2, "Mesh", hub2)
			_add_prop(hub2, hub2.position + Vector3(-0.5, 0, -0.5), hub2.position + Vector3(0.5, 7.0, 0.5), "lamp")
	# police barricades where the avenues leave the district
	var bgeo := Tools.Geo.new()
	var ends := [[Vector3(0, 0, Z_SOUTH - 0.6), Vector3.RIGHT, 40.0], [Vector3(X_MAX - 0.6, 0, CROSS_Z), Vector3.BACK, 40.0], [Vector3(-X_MAX + 0.6, 0, CROSS_Z), Vector3.BACK, 40.0]]
	for e: Array in ends:
		var c: Vector3 = e[0]
		var along: Vector3 = e[1]
		var cnt := int(float(e[2]) / 2.6)
		for k2 in cnt:
			var at := c + along * ((float(k2) + 0.5) / float(cnt) - 0.5) * float(e[2])
			var bb := Basis(along, Vector3.UP, along.cross(Vector3.UP))
			for leg: float in [-1.0, 1.0]:
				bgeo.beam("solid", at + along * leg * 1.0 + bb.z * 0.3, at + along * leg * 1.0 + Vector3(0, 1.1, 0), 0.07, Color(0.6, 0.6, 0.6, 0.5), along)
				bgeo.beam("solid", at + along * leg * 1.0 - bb.z * 0.3, at + along * leg * 1.0 + Vector3(0, 1.1, 0), 0.07, Color(0.6, 0.6, 0.6, 0.5), along)
			for st in 6:
				bgeo.box("solid", Transform3D(bb, at + along * (float(st) - 2.5) * 0.4 + Vector3(0, 0.95, 0)), Vector3(0.4, 0.3, 0.05),
					Color(0.95, 0.8, 0.1, 0.5) if st % 2 == 0 else Color(0.04, 0.04, 0.04, 0.5), 63, Vector2(0.4 if st % 2 == 0 else 0.0, 0.0))
			if k2 % 3 == 1:
				bgeo.ball("solid", Transform3D(Basis.IDENTITY, at + Vector3(0, 1.28, 0)), Vector3(0.13, 0.13, 0.13), Color(1.0, 0.35, 0.05, 0.3), 8, 5, Vector2(10.0 + _rng.randf(), 0.0))
	_mesh_node(bgeo, "Barricades")
	# neon washes the pavement near the busiest corners
	var wash := [[Vector3(-17.0, 6.0, -62.0), Color(1.0, 0.2, 0.55)], [Vector3(17.0, 6.0, -98.0), Color(0.2, 0.9, 1.0)], [Vector3(17.0, 6.0, -62.0), Color(1.0, 0.5, 0.12)],
		[Vector3(-17.0, 6.0, -98.0), Color(0.35, 1.0, 0.45)], [Vector3(-17.5, 5.5, 8.0), Color(0.2, 0.85, 1.0)], [Vector3(17.5, 5.5, -10.0), Color(1.0, 0.22, 0.5)],
		[Vector3(17.5, 5.5, -136.0), Color(1.0, 0.55, 0.15)], [Vector3(-17.5, 5.5, -150.0), Color(0.6, 0.35, 1.0)]]
	for w: Array in wash:
		var l2 := OmniLight3D.new()
		l2.name = "NeonWash"
		l2.light_color = w[1]
		l2.light_energy = 1.5
		l2.omni_range = 17.0
		l2.shadow_enabled = false
		l2.position = w[0]
		add_child(l2)

func _car_mesh(kind: String, paint: Color) -> ArrayMesh:
	var key := "%s_%s" % [kind, paint.to_html()]
	if _car_meshes.has(key):
		return _car_meshes[key]
	var geo := Tools.Geo.new()
	var wdt := 1.82
	var body := Color(paint.r, paint.g, paint.b, 0.25)
	var glass := Color(0.02, 0.03, 0.04, 0.08)
	var black := Color(0.025, 0.025, 0.028, 0.6)
	# side outline in (length, height), pushed across the width
	var lower := PackedVector2Array([Vector2(-2.25, 0.32), Vector2(2.2, 0.32), Vector2(2.3, 0.62), Vector2(2.18, 0.82), Vector2(1.2, 0.93), Vector2(-1.75, 0.95), Vector2(-2.28, 0.86), Vector2(-2.3, 0.5)])
	var xf := Transform3D(Basis(Vector3.BACK, Vector3.UP, Vector3.RIGHT), Vector3(-wdt * 0.5, 0, 0))
	geo.prism("solid", lower, xf, wdt, body, Vector2(0.0, 0.7))
	var cabin := PackedVector2Array([Vector2(-1.62, 0.93), Vector2(1.05, 0.93), Vector2(0.42, 1.42), Vector2(-1.2, 1.44)])
	geo.prism("solid", cabin, Transform3D(Basis(Vector3.BACK, Vector3.UP, Vector3.RIGHT), Vector3(-wdt * 0.5 + 0.09, 0, 0)), wdt - 0.18, glass, Vector2(0.0, 0.5))
	geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(0, 1.445, -0.39)), Vector3(wdt - 0.24, 0.05, 1.66), body, 63, Vector2(0.0, 0.7))
	for pz: float in [-1.2, -0.42, 0.42]:
		for sx: float in [-1.0, 1.0]:
			var lean := 0.0 if pz < 0.3 else 0.62
			geo.beam("solid", Vector3(sx * (wdt * 0.5 - 0.11), 0.93, pz + lean), Vector3(sx * (wdt * 0.5 - 0.13), 1.43, pz), 0.07, body, Vector3.RIGHT, Vector2(0.0, 0.7))
	for wz: float in [-1.42, 1.38]:
		for sx2: float in [-1.0, 1.0]:
			geo.tube("solid", Vector3(sx2 * (wdt * 0.5 - 0.2), 0.33, wz), Vector3(sx2 * (wdt * 0.5 + 0.02), 0.33, wz), 0.33, 0.33, black, 12, 3)
			geo.tube("solid", Vector3(sx2 * (wdt * 0.5 + 0.02), 0.33, wz), Vector3(sx2 * (wdt * 0.5 + 0.03), 0.33, wz), 0.19, 0.19, Color(0.5, 0.5, 0.52, 0.3), 10, 3, Vector2(0.0, 0.9))
	for sx3: float in [-1.0, 1.0]:
		geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(sx3 * 0.62, 0.68, 2.27)), Vector3(0.42, 0.14, 0.06), Color(1.0, 0.96, 0.85, 0.2), 63, Vector2(4.0, 0.0))
		geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(sx3 * 0.66, 0.74, -2.29)), Vector3(0.4, 0.12, 0.05), Color(1.0, 0.06, 0.04, 0.3), 63, Vector2(3.0, 0.0))
	geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(0, 0.5, 2.3)), Vector3(wdt - 0.1, 0.2, 0.08), black, 63)
	geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(0, 0.5, -2.31)), Vector3(wdt - 0.1, 0.2, 0.08), black, 63)
	if kind == "police":
		geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(0, 0.66, 0.2)), Vector3(wdt + 0.012, 0.34, 2.0), Color(0.03, 0.03, 0.035, 0.3), 3)
		geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(0, 1.5, -0.4)), Vector3(1.2, 0.06, 0.34), black, 63)
		geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(-0.32, 1.59, -0.4)), Vector3(0.54, 0.14, 0.26), Color(1.0, 0.05, 0.05, 0.2), 63, Vector2(10.0, 0.0))
		geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(0.32, 1.59, -0.4)), Vector3(0.54, 0.14, 0.26), Color(0.1, 0.25, 1.0, 0.2), 63, Vector2(10.5, 0.0))
	elif kind == "taxi":
		geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(0, 1.54, -0.3)), Vector3(0.46, 0.16, 0.2), Color(1.0, 0.8, 0.2, 0.3), 63, Vector2(3.0, 0.0))
	var m := geo.merged(mats)
	_car_meshes[key] = m
	return m

func _add_car(kind: String, paint: Color, at: Vector3, yaw: float) -> void:
	var hub := Node3D.new()
	hub.name = kind.capitalize()
	hub.position = at
	hub.rotation.y = yaw
	add_child(hub)
	var mi := MeshInstance3D.new()
	mi.mesh = _car_mesh(kind, paint)
	hub.add_child(mi)
	var body := _box_body(hub, Vector3(0, 0.75, 0), Vector3(1.9, 1.5, 4.6))
	var light: OmniLight3D = null
	if kind == "police":
		light = OmniLight3D.new()
		light.light_color = Color(1.0, 0.15, 0.2)
		light.light_energy = 2.2
		light.omni_range = 11.0
		light.shadow_enabled = false
		light.position = Vector3(0, 2.2, -0.4)
		light.set_meta("phase", _rng.randf())
		hub.add_child(light)
	var r := 2.5
	_add_prop(hub, at + Vector3(-r, 0, -r), at + Vector3(r, 1.6, r), "car", body, light)

func _build_vehicles() -> void:
	var paints := [Color(0.5, 0.5, 0.52), Color(0.04, 0.04, 0.05), Color(0.6, 0.6, 0.58), Color(0.3, 0.05, 0.05), Color(0.06, 0.1, 0.25), Color(0.75, 0.75, 0.72)]
	# abandoned in the lanes
	var left := [[-5.2, -14.0, 0.05], [5.6, -36.0, 3.2], [-9.0, -58.0, -0.2], [8.8, -112.0, 3.0], [-5.4, -128.0, 0.1], [5.0, -150.0, 3.25], [-10.4, -158.0, 0.5],
		[-40.0, -74.0, 1.6], [-58.0, -85.0, -1.5], [36.0, -85.0, -1.6], [62.0, -75.5, 1.4], [10.5, -4.0, 2.7]]
	var k := 0
	for d: Array in left:
		if k % 4 == 1:
			_add_car("taxi", Color(0.85, 0.62, 0.06) if k % 8 == 1 else Color(0.1, 0.4, 0.2), Vector3(d[0], 0, d[1]), d[2])
		else:
			_add_car("sedan", paints[_rng.randi() % paints.size()], Vector3(d[0], 0, d[1]), d[2])
		k += 1
	# the police line behind the player, and patrol cars at the crossing's arms
	var police := [[-8.5, 19.5, 1.2], [-2.6, 20.6, 1.75], [3.4, 20.2, 1.4], [9.2, 19.0, 2.1], [84.0, -86.0, 0.3], [-84.0, -74.0, 3.4], [11.0, -64.5, 2.2]]
	for d2: Array in police:
		_add_car("police", Color(0.86, 0.86, 0.84), Vector3(d2[0], 0, d2[1]), d2[2])
	_add_tank(Vector3(-9.5, 0, 7.0), 3.05)
	_add_tank(Vector3(10.0, 0, 2.0), 3.25)

func _add_tank(at: Vector3, yaw: float) -> void:
	var olive := Color(0.105, 0.125, 0.085, 0.7)
	var dark := Color(0.04, 0.045, 0.04, 0.75)
	var hub := Node3D.new()
	hub.name = "Tank"
	hub.position = at
	hub.rotation.y = yaw
	add_child(hub)
	var geo := Tools.Geo.new()
	var hull := PackedVector2Array([Vector2(-3.4, 0.55), Vector2(3.0, 0.55), Vector2(3.55, 1.05), Vector2(2.2, 1.62), Vector2(-3.3, 1.62), Vector2(-3.55, 1.2)])
	geo.prism("solid", hull, Transform3D(Basis(Vector3.BACK, Vector3.UP, Vector3.RIGHT), Vector3(-1.2, 0, 0)), 2.4, olive, Vector2(0.0, 0.5))
	for sx: float in [-1.0, 1.0]:
		var track := PackedVector2Array([Vector2(-3.3, 0.0), Vector2(3.0, 0.0), Vector2(3.6, 0.5), Vector2(3.35, 1.02), Vector2(-3.3, 1.05), Vector2(-3.65, 0.6)])
		geo.prism("solid", track, Transform3D(Basis(Vector3.BACK, Vector3.UP, Vector3.RIGHT), Vector3(sx * 1.55 - 0.33, 0, 0)), 0.66, dark, Vector2(0.0, 0.4))
		for w in 6:
			var wz := -2.75 + float(w) * 1.1
			geo.tube("solid", Vector3(sx * 1.88, 0.42, wz), Vector3(sx * 1.92, 0.42, wz), 0.4, 0.4, olive, 12, 3, Vector2(0.0, 0.5))
		geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(sx * 1.55, 1.12, -0.1)), Vector3(0.74, 0.08, 7.0), olive, 63, Vector2(0.0, 0.5))
		for sk in 5:
			geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(sx * 1.93, 0.86, -2.6 + float(sk) * 1.3)), Vector3(0.04, 0.5, 1.2), olive, 63, Vector2(0.0, 0.5))
	geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(0, 1.7, -2.5)), Vector3(2.0, 0.16, 1.5), dark, 63)
	for hx: float in [-0.8, 0.8]:
		geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(hx, 1.0, 3.5)), Vector3(0.3, 0.16, 0.08), Color(1.0, 0.95, 0.8, 0.3), 63, Vector2(3.0, 0.0))
	_mesh_node(geo, "Hull", hub)
	var turret := Node3D.new()
	turret.name = "Turret"
	turret.position = Vector3(0, 1.62, -0.2)
	hub.add_child(turret)
	var tg := Tools.Geo.new()
	tg.ball("solid", Transform3D(Basis.IDENTITY, Vector3(0, 0.3, 0)), Vector3(1.45, 0.62, 1.95), olive, 14, 8, Vector2(0.0, 0.5), 0.0, PI * 0.62)
	tg.box("solid", Transform3D(Basis.IDENTITY, Vector3(0, 0.34, 1.75)), Vector3(1.1, 0.6, 0.7), olive, 63, Vector2(0.0, 0.5))
	tg.box("solid", Transform3D(Basis.IDENTITY, Vector3(0, 0.36, -1.9)), Vector3(1.9, 0.56, 1.0), olive, 63, Vector2(0.0, 0.5))
	tg.tube("solid", Vector3(0, 0.36, 2.0), Vector3(0, 0.36, 6.4), 0.12, 0.1, dark, 10, 0, Vector2(0.0, 0.8))
	tg.tube("solid", Vector3(0, 0.36, 3.6), Vector3(0, 0.36, 4.3), 0.17, 0.17, dark, 10, 3, Vector2(0.0, 0.8))
	tg.tube("solid", Vector3(0, 0.36, 6.2), Vector3(0, 0.36, 6.6), 0.15, 0.15, dark, 10, 3, Vector2(0.0, 0.8))
	tg.tube("solid", Vector3(0.6, 0.8, -0.3), Vector3(0.6, 1.0, -0.3), 0.36, 0.34, olive, 10, 2, Vector2(0.0, 0.5))
	tg.tube("solid", Vector3(-0.9, 0.7, -1.4), Vector3(-0.9, 3.0, -1.5), 0.015, 0.01, dark, 4)
	tg.box("solid", Transform3D(Basis.IDENTITY, Vector3(-0.55, 0.95, 0.3)), Vector3(0.3, 0.26, 0.5), dark, 63)
	_mesh_node(tg, "Mesh", turret)
	var body := _box_body(hub, Vector3(0, 1.0, 0), Vector3(3.9, 2.0, 7.2))
	_add_prop(hub, at + Vector3(-3.6, 0, -3.6), at + Vector3(3.6, 2.6, 3.6), "tank", body)
	_tanks.append({"node": hub, "turret": turret, "t": _rng.randf_range(3.0, 7.0)})

## The red and white broadcast tower beyond the north end of the avenue.
func _build_tower() -> void:
	var geo := Tools.Geo.new()
	var base := Vector3(46.0, 0.0, -318.0)
	var total := 168.0
	var levels := 22
	var red := Color(0.92, 0.2, 0.05, 0.5)
	var white := Color(0.9, 0.9, 0.86, 0.5)
	var lit := Vector2(0.75, 0.3)
	var prev: Array[Vector3] = []
	for lv in levels + 1:
		var t := float(lv) / float(levels)
		var hw := 2.2 + 31.0 * pow(1.0 - t, 2.4)
		var y := total * 0.86 * t
		var ring: Array[Vector3] = [base + Vector3(-hw, y, -hw), base + Vector3(hw, y, -hw), base + Vector3(hw, y, hw), base + Vector3(-hw, y, hw)]
		var col := red if (lv / 3) % 2 == 0 else white
		var wd := lerpf(1.3, 0.45, t)
		for c in 4:
			geo.beam("solid", ring[c], ring[(c + 1) % 4], wd * 0.6, col, Vector3.UP, lit)
			if lv > 0:
				geo.beam("solid", prev[c], ring[c], wd, col, Vector3.RIGHT, lit)
				geo.beam("solid", prev[c], ring[(c + 1) % 4], wd * 0.45, col, Vector3.UP, lit)
				geo.beam("solid", prev[(c + 1) % 4], ring[c], wd * 0.45, col, Vector3.UP, lit)
		prev = ring
	# two observation decks and the mast
	for d: Array in [[0.34, 7.0, 15.0], [0.62, 5.0, 8.5]]:
		var y2 := total * 0.86 * float(d[0])
		geo.box("solid", Transform3D(Basis.IDENTITY, base + Vector3(0, y2, 0)), Vector3(float(d[2]) * 2.0, float(d[1]), float(d[2]) * 2.0), white, 63, Vector2(0.45, 0.2))
		geo.box("solid", Transform3D(Basis.IDENTITY, base + Vector3(0, y2, 0)), Vector3(float(d[2]) * 2.0 + 0.1, float(d[1]) * 0.4, float(d[2]) * 2.0 + 0.1), Color(1.0, 0.85, 0.6, 0.3), 51, Vector2(2.4, 0.0))
	geo.tube("solid", base + Vector3(0, total * 0.86, 0), base + Vector3(0, total, 0), 1.1, 0.2, white, 8, 0, lit)
	geo.ball("solid", Transform3D(Basis.IDENTITY, base + Vector3(0, total, 0)), Vector3(0.8, 0.8, 0.8), Color(1.0, 0.1, 0.05, 0.3), 8, 5, Vector2(10.0, 0.0))
	var mi := _mesh_node(geo, "BroadcastTower")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var glow := OmniLight3D.new()
	glow.name = "TowerGlow"
	glow.light_color = Color(1.0, 0.5, 0.2)
	glow.light_energy = 3.0
	glow.omni_range = 120.0
	glow.shadow_enabled = false
	glow.position = base + Vector3(0, 60.0, 30.0)
	add_child(glow)

func _cone_mesh(length: float, radius: float, col: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 28
	var rings := 6
	var slope := radius / length
	for j in sides:
		var a0 := TAU * float(j) / float(sides)
		var a1 := TAU * float(j + 1) / float(sides)
		var n0 := Vector3(cos(a0), sin(a0), slope).normalized()
		var n1 := Vector3(cos(a1), sin(a1), slope).normalized()
		for k in rings:
			var f0 := float(k) / float(rings)
			var f1 := float(k + 1) / float(rings)
			var corners := [[a0, f0, n0], [a1, f0, n1], [a1, f1, n1], [a0, f0, n0], [a1, f1, n1], [a0, f1, n0]]
			for c: Array in corners:
				var f: float = c[1]
				var ang: float = c[0]
				# bright at the lamp, thinning out along the throw
				st.set_color(Color(col.r, col.g, col.b, col.a * pow(1.0 - f, 1.6) * smoothstep(0.0, 0.04, f + 0.02)))
				st.set_normal(c[2])
				st.set_uv(Vector2(ang / TAU, f))
				st.add_vertex(Vector3(cos(ang) * radius * f, sin(ang) * radius * f, -length * f))
	return st.commit()

func _build_searchlights() -> void:
	var spots := [Vector3(-30.0, 0.0, -210.0), Vector3(96.0, 0.0, -196.0)]
	for i in spots.size():
		var piv := Node3D.new()
		piv.name = "Searchlight%d" % i
		piv.position = spots[i]
		add_child(piv)
		var mi := MeshInstance3D.new()
		mi.mesh = _cone_mesh(260.0, 9.0, Color(0.62, 0.74, 1.0, 0.55))
		mi.material_override = mats["cone"]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		piv.add_child(mi)
		_search.append({"node": piv, "phase": float(i) * 2.1, "speed": 0.23 + 0.08 * float(i)})

func _build_helicopters() -> void:
	for i in helicopter_count:
		var hub := Node3D.new()
		hub.name = "Helicopter%d" % i
		add_child(hub)
		var geo := Tools.Geo.new()
		var navy := Color(0.05, 0.06, 0.08, 0.4)
		geo.ball("solid", Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.3)), Vector3(1.05, 1.1, 2.5), navy, 12, 8, Vector2(0.0, 0.5))
		geo.ball("solid", Transform3D(Basis.IDENTITY, Vector3(0, 0.1, 1.5)), Vector3(0.9, 0.85, 1.35), Color(0.02, 0.03, 0.04, 0.1), 12, 8, Vector2(0.0, 0.6))
		geo.tube("solid", Vector3(0, 0.3, -1.6), Vector3(0, 0.75, -6.4), 0.42, 0.14, navy, 8, 0, Vector2(0.0, 0.5))
		var fin := PackedVector2Array([Vector2(-6.7, 0.5), Vector2(-5.7, 0.5), Vector2(-6.3, 2.1), Vector2(-7.0, 2.1)])
		geo.prism("solid", fin, Transform3D(Basis(Vector3.BACK, Vector3.UP, Vector3.RIGHT), Vector3(-0.05, 0, 0)), 0.1, navy)
		geo.box("solid", Transform3D(Basis.IDENTITY, Vector3(0, 0.9, -6.2)), Vector3(2.2, 0.06, 0.5), navy, 63)
		geo.tube("solid", Vector3(0, 1.0, 0.1), Vector3(0, 1.55, 0.1), 0.16, 0.12, navy, 8, 0)
		for sx: float in [-1.0, 1.0]:
			geo.tube("solid", Vector3(sx * 1.05, -1.35, -1.3), Vector3(sx * 1.05, -1.35, 2.0), 0.06, 0.06, navy, 6)
			for sz: float in [-0.7, 1.2]:
				geo.tube("solid", Vector3(sx * 0.7, -0.8, sz), Vector3(sx * 1.05, -1.35, sz), 0.045, 0.045, navy, 5)
			geo.ball("solid", Transform3D(Basis.IDENTITY, Vector3(sx * 1.08, 0.0, 0.2)), Vector3(0.09, 0.09, 0.09), Color(1.0, 0.1, 0.05, 0.3) if sx < 0.0 else Color(0.1, 1.0, 0.3, 0.3), 6, 4, Vector2(5.0, 0.0))
		geo.ball("solid", Transform3D(Basis.IDENTITY, Vector3(0, -1.05, 0.2)), Vector3(0.12, 0.12, 0.12), Color(1.0, 1.0, 1.0, 0.3), 6, 4, Vector2(10.0 + float(i) * 0.31, 0.0))
		_mesh_node(geo, "Mesh", hub)
		var rotor := Node3D.new()
		rotor.name = "Rotor"
		rotor.position = Vector3(0, 1.58, 0.1)
		hub.add_child(rotor)
		var rg := Tools.Geo.new()
		for b in 4:
			rg.box("solid", Transform3D(Basis(Vector3.UP, float(b) * PI * 0.5), Vector3.ZERO).translated_local(Vector3(0, 0, 2.9)), Vector3(0.3, 0.035, 5.6), Color(0.03, 0.03, 0.03, 0.5), 63)
		_mesh_node(rg, "Blades", rotor)
		var lamp := SpotLight3D.new()
		lamp.name = "Searchlight"
		lamp.light_color = Color(0.8, 0.88, 1.0)
		lamp.light_energy = 16.0
		lamp.spot_range = 150.0
		lamp.spot_angle = 9.0
		lamp.shadow_enabled = false
		lamp.position = Vector3(0, -1.0, 1.4)
		hub.add_child(lamp)
		var cone := MeshInstance3D.new()
		cone.mesh = _cone_mesh(90.0, 6.5, Color(0.7, 0.8, 1.0, 0.4))
		cone.material_override = mats["cone"]
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lamp.add_child(cone)
		_helis.append({"node": hub, "rotor": rotor, "lamp": lamp, "a": float(i) * TAU / float(maxi(helicopter_count, 1)), "r": 72.0 + 24.0 * float(i), "h": 46.0 + 13.0 * float(i),
			"speed": (0.16 + 0.04 * float(i)) * (1.0 if i % 2 == 0 else -1.0), "centre": focus})

func _build_weather() -> void:
	if not rain_enabled:
		return
	_rain = GPUParticles3D.new()
	_rain.name = "Rain"
	_rain.amount = rain_amount
	_rain.lifetime = 1.0
	_rain.preprocess = 1.0
	_rain.local_coords = false
	_rain.visibility_aabb = AABB(Vector3(-40, -30, -40), Vector3(80, 60, 80))
	_rain.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(26.0, 1.0, 26.0)
	pm.direction = Vector3(0.12, -1.0, 0.05)
	pm.spread = 2.5
	pm.initial_velocity_min = 24.0
	pm.initial_velocity_max = 30.0
	pm.gravity = Vector3(0.0, -6.0, 0.0)
	_rain.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.014, 0.8)
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.albedo_color = Color(0.62, 0.7, 0.85, 0.22)
	rm.cull_mode = BaseMaterial3D.CULL_DISABLED
	rm.disable_receive_shadows = true
	q.material = rm
	_rain.draw_pass_1 = q
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rain)

func _build_sounds() -> void:
	_streams = {"thud": Sounds.thud(), "rumble": Sounds.rumble(), "thunder": Sounds.thunder(), "crash": Sounds.crash()}
	var bus := "SFX" if AudioServer.get_bus_index("SFX") != -1 else "Master"
	for i in 6:
		var p := AudioStreamPlayer.new()
		p.name = "CitySound%d" % i
		p.bus = bus
		add_child(p)
		_players.append(p)
	if rain_enabled:
		_rain_snd = AudioStreamPlayer.new()
		_rain_snd.name = "RainSound"
		_rain_snd.stream = Sounds.rain_loop()
		_rain_snd.volume_db = sound_volume_db - 16.0
		_rain_snd.bus = bus
		add_child(_rain_snd)
		_rain_snd.play()

## Plays one of the city's sounds, quieter the farther `at` is from the player.
func play_sound(key: String, at: Vector3, gain_db: float = 0.0, pitch: float = 1.0) -> void:
	if not _streams.has(key):
		return
	var dist := 0.0
	if player != null and is_instance_valid(player):
		dist = at.distance_to(player.global_position)
	var p: AudioStreamPlayer = null
	for c in _players:
		if not c.playing:
			p = c
			break
	if p == null:
		p = _players[randi() % _players.size()]
	p.stream = _streams[key]
	p.volume_db = sound_volume_db + gain_db - clampf(dist * 0.11, 0.0, 16.0)
	p.pitch_scale = pitch * randf_range(0.93, 1.07)
	p.play()

# ================================================================= damage

func _prop_touch(p: Dictionary, centre: Vector3, radius: float) -> bool:
	var lo: Vector3 = p["lo"]
	var hi: Vector3 = p["hi"]
	var dx := maxf(maxf(lo.x - centre.x, centre.x - hi.x), 0.0)
	var dy := maxf(maxf(lo.y - centre.y, centre.y - hi.y), 0.0)
	var dz := maxf(maxf(lo.z - centre.z, centre.z - hi.z), 0.0)
	return dx * dx + dy * dy + dz * dz < radius * radius

## A ball of force (a foot, the tail, the body pushing through): towers it touches crumble, street things in it are
## flattened or thrown. dir = the way the force moves. strength 3+ brings any tower down whole.
func damage_ball(centre: Vector3, radius: float, dir: Vector3, strength: float = 1.0, crush_props: bool = true) -> void:
	for b in buildings:
		if int(b.get("state")) != 2 and bool(b.call("touches", centre, radius)):
			b.call("hit", centre.y, dir, strength)
	if not crush_props:
		return
	for p: Dictionary in props:
		if not bool(p["done"]) and _prop_touch(p, centre, radius):
			_smash(p, centre, dir)

## The hyper beam from a to b: every tower it passes through is cut at that height.
func damage_ray(a: Vector3, b: Vector3) -> void:
	var dir := (b - a)
	for bd in buildings:
		if int(bd.get("state")) == 2:
			continue
		var y: float = bd.call("crossed_by", a, b)
		if y >= 0.0:
			bd.call("hit", y, dir, 1.0)
	damage_ball(b, 5.0, dir, 1.0, true)

# ---------------------------------------------------------------- the eight sections

const SECTION_COUNT := 8

## Which section a spot is in: 0..7 = band (south to north) * 2 + (0 west of the avenue, 1 east).
func section_of(at: Vector3) -> int:
	var band := 0
	for line in section_lines:
		if at.z < line:
			band += 1
	return mini(band, 3) * 2 + (1 if at.x >= 0.0 else 0)

## The ground a section covers (x, z).
func section_rect(id: int) -> Rect2:
	var band := clampi(id / 2, 0, 3)
	var z_hi := Z_SOUTH if band == 0 else section_lines[band - 1]
	var z_lo := Z_NORTH if band == 3 else section_lines[band]
	var x0 := 0.0 if id % 2 == 1 else -X_MAX
	return Rect2(x0, z_lo, X_MAX, z_hi - z_lo)

func section_towers(id: int, standing_only: bool = true) -> Array:
	var out: Array = []
	for b in buildings:
		if int(b.get("section")) == id and (not standing_only or int(b.get("state")) != 2):
			out.append(b)
	return out

## The middle of what still stands in a section (of all its towers once none do).
func section_centre(id: int) -> Vector3:
	var list := section_towers(id)
	if list.is_empty():
		list = section_towers(id, false)
	var c := Vector3.ZERO
	for b: Node3D in list:
		c += b.global_position + Vector3(0, float(b.call("current_height")) * 0.5, 0)
	return c / float(maxi(list.size(), 1))

## A section for the hyper beam, picked at random from those with towers still standing (-1 = the city is gone).
func pick_section() -> int:
	var open: Array = []
	for id in SECTION_COUNT:
		if not section_towers(id).is_empty():
			open.append(id)
	if open.is_empty():
		return -1
	return int(open[randi() % open.size()])

## The beam is charging for this section: its towers get their break lines ready.
func prepare_section(id: int) -> void:
	for b: Node3D in section_towers(id):
		b.call("prepare_break")

## Points the beam is swept through, as seen from `from`: one side of the section to the other, through every
## tower still standing, at about a third of its height.
func section_sweep(id: int, from: Vector3) -> PackedVector3Array:
	var list := section_towers(id)
	if list.is_empty():
		list = section_towers(id, false)
	var mid := section_centre(id)
	var base := atan2(mid.x - from.x, mid.z - from.z)
	var keyed: Array = []
	for b: Node3D in list:
		var o := b.global_position
		var ang := wrapf(atan2(o.x - from.x, o.z - from.z) - base, -PI, PI)
		keyed.append([ang, Vector3(o.x, clampf(float(b.call("current_height")) * 0.35, 4.0, 18.0), o.z), b.get("size")])
	keyed.sort_custom(func(a: Array, b2: Array) -> bool: return float(a[0]) < float(b2[0]))
	var pts := PackedVector3Array()
	for k in keyed.size():
		var c: Vector3 = keyed[k][1]
		var sz: Vector3 = keyed[k][2]
		var side := Vector3(from.z - c.z, 0.0, c.x - from.x).normalized() # to the right as seen from `from`
		var half := maxf(sz.x, sz.z) * 0.5
		if k == 0:
			pts.append(c + side * (half + 6.0))
		pts.append(c + side * half * 0.5)
		pts.append(c - side * half * 0.5)
		if k == keyed.size() - 1:
			pts.append(c - side * (half + 6.0))
	return pts

## The hyper beam from a to b, loosed at one section: its towers burst apart where the beam goes through them;
## towers of other sections that stand in the way are cut at that height.
func beam_ray(a: Vector3, b: Vector3, id: int) -> void:
	var dir := b - a
	for bd in buildings:
		if int(bd.get("state")) == 2:
			continue
		var y: float = bd.call("crossed_by", a, b)
		if y < 0.0:
			continue
		if int(bd.get("section")) == id:
			var o: Vector3 = bd.global_position
			bd.call("blast", Vector3(o.x, y, o.z) - dir.normalized() * 6.0, dir)
		else:
			bd.call("hit", y, dir, 1.0)
	for p: Dictionary in props:
		if not bool(p["done"]) and _prop_touch(p, b, 5.0):
			_smash(p, b, dir)

## The beam has passed: nothing of the section is left standing, and nothing in its streets is whole.
func raze_section(id: int, from: Vector3) -> void:
	for b: Node3D in section_towers(id):
		var o := b.global_position
		b.call("blast", Vector3(o.x, float(b.call("current_height")) * 0.4, o.z), o - from)
	var rect := section_rect(id)
	for p: Dictionary in props:
		if bool(p["done"]) or String(p["kind"]) == "span" or String(p["kind"]) == "train" or String(p["kind"]) == "bridge":
			continue
		var at: Vector3 = (p["node"] as Node3D).global_position
		if rect.has_point(Vector2(at.x, at.z)) and absf(at.x) > WALK_HALF - 4.0:
			_smash(p, from, at - from)

## The ground jumps at `at`: towers within `radius` shudder.
func quake_at(at: Vector3, radius: float, amount: float) -> void:
	for b in buildings:
		if int(b.get("state")) == 2:
			continue
		# measured to the nearest wall, not to the middle of the block
		var sz: Vector3 = b.get("size")
		var dx := maxf(absf(at.x - b.global_position.x) - sz.x * 0.5, 0.0)
		var dz := maxf(absf(at.z - b.global_position.z) - sz.z * 0.5, 0.0)
		var d := sqrt(dx * dx + dz * dz)
		if d < radius:
			var f := 1.0 - d / radius
			b.call("shake", amount * maxf(f, 0.2), amount * f * f * tremor_stress)
	for p: Dictionary in props:
		if bool(p["done"]) or p["light"] == null:
			continue
		var l: Light3D = p["light"]
		if l.global_position.distance_to(at) < radius * 1.4:
			var e := l.light_energy
			var tw := create_tween()
			tw.tween_property(l, "light_energy", e * 0.15, 0.05)
			tw.tween_property(l, "light_energy", e, 0.5)

func _smash(p: Dictionary, from: Vector3, dir: Vector3) -> void:
	p["done"] = true
	var node: Node3D = p["node"]
	var kind: String = p["kind"]
	var body: Node = p["body"]
	if body != null and is_instance_valid(body):
		body.queue_free()
	var light: Light3D = p["light"]
	if light != null and is_instance_valid(light):
		light.queue_free()
	p["light"] = null
	var at := node.global_position
	dir.y = 0.0
	if dir.length_squared() < 0.001:
		dir = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
	dir = dir.normalized()
	match kind:
		"car", "tank":
			var from_above := from.y < 6.0 and Vector2(from.x - at.x, from.z - at.z).length() < 6.0
			var tw := create_tween()
			if from_above:
				# trodden flat
				tw.tween_property(node, "scale", Vector3(1.12, 0.2 if kind == "car" else 0.42, 1.08), 0.1)
			else:
				# batted down the street
				var land := at + dir * randf_range(9.0, 18.0)
				land.x = clampf(land.x, -X_MAX + 3.0, X_MAX - 3.0)
				land.z = clampf(land.z, Z_NORTH + 3.0, Z_SOUTH - 3.0)
				tw.set_parallel(true)
				tw.tween_property(node, "position:x", land.x, 0.75)
				tw.tween_property(node, "position:z", land.z, 0.75)
				tw.tween_property(node, "position:y", 4.5, 0.36).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				tw.tween_property(node, "position:y", 0.55, 0.39).set_delay(0.36).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
				tw.tween_property(node, "rotation", node.rotation + Vector3(randf_range(2.0, 4.0), randf_range(-2.0, 2.0), PI), 0.75)
				tw.tween_property(node, "scale", Vector3(1.0, 0.62, 0.9), 0.75)
			if fx != null:
				fx.call("sparks", at + Vector3(0, 0.8, 0), 22, Color(1.0, 0.75, 0.3), 9.0, 1.0)
				fx.call("dust", at, 3.0, 5, 0.6)
				fx.call("smoke_source", at + Vector3(0, 0.4, 0), 30.0, 1.5, true)
			for k in range(_tanks.size() - 1, -1, -1):
				if _tanks[k]["node"] == node:
					_tanks.remove_at(k)
			play_sound("crash", at, -3.0)
		"lamp":
			var axis := Vector3.UP.cross(dir).normalized()
			var tw2 := create_tween()
			tw2.tween_property(node, "quaternion", Quaternion(axis, 1.5) * node.quaternion, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			if fx != null:
				fx.call("sparks", at + Vector3(0, 8.0, 0), 16, Color(0.7, 0.85, 1.0), 7.0, 0.6)
		_:
			# a span of the line, a railway car, the footbridge: it drops into the street
			var lo: Vector3 = p["lo"]
			var hi: Vector3 = p["hi"]
			var drop := lo.y - 0.6 if kind != "bridge" else 4.4
			if kind == "train":
				drop = RAIL_Y - 1.2
			var tw3 := create_tween()
			tw3.set_parallel(true)
			tw3.tween_property(node, "position:y", node.position.y - drop, 0.62).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw3.tween_property(node, "rotation", node.rotation + Vector3(randf_range(-0.16, 0.16), randf_range(-0.12, 0.12), randf_range(-0.22, 0.22)), 0.62)
			var mid := (lo + hi) * 0.5
			var ext := hi - lo
			var land2 := Vector3(mid.x, 0.0, mid.z)
			tw3.chain().tween_callback(func() -> void:
				if fx != null:
					fx.call("dust", land2, maxf(ext.x, ext.z) * 0.5, 16, 1.4)
					fx.call("debris", land2 + Vector3(0, 1.5, 0), Vector3(ext.x, 2.0, ext.z), 22, 11.0, 7.0, Color(0.3, 0.3, 0.31))
					fx.call("scar", land2, maxf(ext.x, ext.z) * 0.45, 0)
				quake.emit(0.45, 0.6)
				crush.emit(land2, maxf(ext.x, ext.z) * 0.5 + 1.5, building_slam_damage)
				play_sound("crash", land2, 2.0, 0.7))
			if fx != null:
				fx.call("sparks", mid, 40, Color(0.6, 0.8, 1.0), 12.0, ext.x * 0.3)
				fx.call("flash", mid, 5.0, Color(0.6, 0.8, 1.0), 0.2, 4.0)
				fx.call("debris", mid, ext, 14, 8.0, 4.0, Color(0.3, 0.3, 0.31))
			play_sound("crash", mid, 0.0)

func _on_building_crumbled(b: Node3D, total: bool) -> void:
	quake.emit(0.7 if total else 0.5, 1.6 if total else 0.9)
	play_sound("rumble", b.global_position, 3.0 if total else 0.0, 1.0 if total else 1.25)
	lightning(0.35)

func _on_building_slammed(at: Vector3, radius: float, damage: float) -> void:
	quake.emit(0.6, 0.7)
	crush.emit(at, radius, damage)
	# whatever stood in the street there is buried
	for p: Dictionary in props:
		if not bool(p["done"]) and String(p["kind"]) != "span" and String(p["kind"]) != "train" and _prop_touch(p, at + Vector3(0, 1.0, 0), radius * 0.8):
			_smash(p, at, Vector3.ZERO)

# ================================================================= weather and life

## A stroke of lightning: the sky and the street flare. strength 0..1.
func lightning(strength: float = 1.0) -> void:
	_flash_queue.append([0.0, strength])
	if strength > 0.6:
		_flash_queue.append([randf_range(0.09, 0.2), strength * 0.6])
	if _sky_mat != null:
		var a := randf() * TAU
		_sky_mat.set_shader_parameter("flash_dir", Vector3(cos(a), randf_range(0.35, 0.8), sin(a)))

func _process(delta: float) -> void:
	_time += delta
	_flash_next -= delta
	if _flash_next <= 0.0:
		_flash_next = randf_range(lightning_min_gap, lightning_max_gap)
		lightning(1.0)
		var tw := create_tween()
		tw.tween_interval(randf_range(0.5, 1.6))
		tw.tween_callback(func() -> void: play_sound("thunder", focus, -4.0))
	for k in range(_flash_queue.size() - 1, -1, -1):
		var q: Array = _flash_queue[k]
		q[0] = float(q[0]) - delta
		if float(q[0]) <= 0.0:
			_flash = maxf(_flash, float(q[1]))
			_flash_queue.remove_at(k)
	if _flash > 0.0 or _flash_shown > 0.0:
		_flash = maxf(_flash - delta * 5.0, 0.0)
		_flash_shown = _flash
		if _sky_mat != null:
			_sky_mat.set_shader_parameter("flash", _flash)
		if sun != null:
			sun.light_energy = _sun_base + _flash * 2.6
	var cam := get_viewport().get_camera_3d()
	if _rain != null and cam != null:
		_rain.global_position = cam.global_position + Vector3(0, 16.0, 0) - cam.global_transform.basis.z * 9.0
	for s: Dictionary in _search:
		var n: Node3D = s["node"]
		var ph: float = float(s["phase"]) + _time * float(s["speed"])
		n.rotation = Vector3(0.95 + 0.3 * sin(ph * 0.7), 0.0, 0.0)
		n.rotate_y(0.5 * sin(ph) + PI)
	for h: Dictionary in _helis:
		var node: Node3D = h["node"]
		var a2: float = float(h["a"]) + delta * float(h["speed"])
		h["a"] = a2
		var c: Vector3 = (h["centre"] as Vector3).lerp(focus, minf(delta * 0.4, 1.0))
		h["centre"] = c
		var r: float = h["r"]
		var pos := Vector3(c.x + cos(a2) * r, float(h["h"]) + sin(_time * 0.6 + r) * 2.0, c.z + sin(a2) * r)
		var tangent := Vector3(-sin(a2), 0.0, cos(a2)) * signf(float(h["speed"]))
		node.global_transform = Transform3D(Basis.looking_at(-tangent, Vector3.UP).rotated(tangent, -0.16 * signf(float(h["speed"]))), pos)
		(h["rotor"] as Node3D).rotate_y(delta * 38.0)
		var lamp: SpotLight3D = h["lamp"]
		var aim := focus + Vector3(0, 4.0, 0)
		if lamp.global_position.distance_squared_to(aim) > 1.0:
			lamp.look_at(aim, Vector3.UP)
	for t: Dictionary in _tanks:
		var hub: Node3D = t["node"]
		var turret: Node3D = t["turret"]
		var to := hub.global_transform.affine_inverse() * focus
		var yaw := atan2(to.x, to.z)
		turret.rotation.y = lerp_angle(turret.rotation.y, yaw, minf(delta * 0.8, 1.0))
		turret.rotation.x = lerpf(turret.rotation.x, -clampf(atan2(to.y - 2.0, Vector2(to.x, to.z).length()), 0.0, 0.5), minf(delta, 1.0))
		t["t"] = float(t["t"]) - delta
		if float(t["t"]) <= 0.0:
			t["t"] = randf_range(5.0, 9.0)
			var muzzle := turret.global_transform * Vector3(0, 0.36, 6.7)
			if fx != null:
				fx.call("flash", muzzle, 2.4, Color(1.0, 0.75, 0.4), 0.14, 5.0)
				fx.call("dust", muzzle - Vector3(0, 1.5, 0), 3.0, 4, 0.4, Color(0.2, 0.2, 0.2, 0.3), 1.5)
			play_sound("thud", muzzle, -5.0, 1.9)
			var hit := focus + Vector3(randf_range(-3.0, 3.0), randf_range(-4.0, 3.0), randf_range(-3.0, 3.0))
			var tw2 := create_tween()
			tw2.tween_interval(clampf(muzzle.distance_to(hit) / 320.0, 0.05, 0.6))
			tw2.tween_callback(func() -> void:
				if fx != null:
					fx.call("flash", hit, 2.8, Color(1.0, 0.7, 0.3), 0.2, 3.0)
					fx.call("sparks", hit, 10, Color(1.0, 0.7, 0.3), 9.0, 0.5))
	for p: Dictionary in props:
		if p["light"] != null and String(p["kind"]) == "car":
			var l: OmniLight3D = p["light"]
			var ph2 := fposmod(_time * 2.4 + float(l.get_meta("phase", 0.0)), 1.0)
			l.light_color = Color(1.0, 0.12, 0.15) if ph2 < 0.5 else Color(0.15, 0.3, 1.0)
