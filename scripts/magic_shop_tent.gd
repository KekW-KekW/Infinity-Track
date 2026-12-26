extends RefCounted
## Magic Shop car (magic_shop_car_1) tent pass, called once by magic_shop_car_1.gd in place of the four loose tarps.
## Turns the car into a big medieval pavilion that still follows the train-car arch:
##   canopy   : striped, patched canvas roof lashed to wooden hoops at every steel rib, sagging in each bay
##   valance  : dagged two-colour fringe with a gilt band along both eaves
##   swags    : dyed tarps slung hoop to hoop under the canopy, pennant lines across the hoops
##   drapes   : gathered tie-back curtains on the clear rib posts, parted door flaps framing the EXIT
##   tapestry : the knight-and-dragon tapestry on its own rod on the right wall, with candle sconces
## Decor only: no collision, no shop logic. `car` is the magic_shop_car_1 node (its cloth / wood / beam helpers are reused).

const HALF_W := 5.0
const HEIGHT := 5.0
const ARCH_Y := 2.9
const RIB_Z: Array[float] = [12.5, 7.5, 2.5, -2.5, -7.5, -12.5]

## Point of the canopy across the car. a: -1 left eave .. 0 ridge .. 1 right eave. s: 0 at a hoop .. 1 mid-bay.
static func _surf(a: float, z: float, inset: float, sag: float, s: float) -> Vector3:
	var ang := (1.0 - absf(a)) * PI * 0.5
	var ie := inset + sag * s * pow(sin(ang), 0.7)
	return Vector3(signf(a) * (HALF_W - 0.12 - ie * 0.5) * cos(ang), ARCH_Y + 0.1 + (HEIGHT - 0.2 - ARCH_Y - ie) * sin(ang), z)

static func _commit(st: SurfaceTool, parent: Node, mat: Material, node_name: String) -> MeshInstance3D:
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func _grid(st: SurfaceTool, pts: Array, uvs: Array, nu: int, nv: int) -> void:
	for j in nv:
		for i in nu:
			var a: int = j * (nu + 1) + i
			for k: int in [a, a + 1, a + nu + 1, a + 1, a + nu + 2, a + nu + 1]:
				st.set_uv(uvs[k])
				st.add_vertex(pts[k])

static func build(car: Node3D, root: Node3D) -> void:
	var tent := Node3D.new()
	tent.name = "TentPass"
	root.add_child(tent)
	_canopy(car, tent)
	_hoops(car, tent)
	_valance(car, tent)
	_swags(car, tent)
	_drapes(car, tent)
	if bool(car.get("tapestry_enabled")):
		_tapestry(car, tent)

# ---------------------------------------------------------------- canopy

## Striped roof: every bay between two hoops is cut into gores that run eave to eave; the gores cycle through
## tent_stripe_colors, each a patched canvas of that dye.
static func _canopy(car: Node3D, tent: Node3D) -> void:
	var cols: Array = car.get("tent_stripe_colors")
	if cols.is_empty():
		cols = [Color(0.66, 0.58, 0.45)]
	var sag: float = car.get("tent_canopy_sag")
	var gores_per_bay := 5
	var tools: Array = []
	for c in cols:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		tools.append(st)
	var nu := 30
	var nv := 3
	var gore := 0
	for bay in RIB_Z.size() - 1:
		var za: float = RIB_Z[bay]
		var zb: float = RIB_Z[bay + 1]
		for g in gores_per_bay:
			var st: SurfaceTool = tools[gore % tools.size()]
			var pts: Array = []
			var uvs: Array = []
			for j in nv + 1:
				var v := (float(g) + float(j) / float(nv)) / float(gores_per_bay)
				for i in nu + 1:
					var a := -1.0 + 2.0 * float(i) / float(nu)
					var p := _surf(a, lerpf(za, zb, v), 0.3, sag, sin(PI * v))
					p.y -= 0.025 * sin(a * 21.0 + v * 9.0 + float(bay) * 2.3) * sin(PI * v)
					pts.append(p)
					uvs.append(Vector2(float(i) / float(nu) * 5.0, float(j) / float(nv) * 0.5 + float(gore) * 0.37))
			_grid(st, pts, uvs, nu, nv)
			gore += 1
	for k in tools.size():
		var m: StandardMaterial3D = car.call("_uv_mat", car.call("_canvas_tex", cols[k]), 0.95, Color.WHITE)
		_commit(tools[k], tent, m, "Canopy_%d" % k)

## Wooden bows under the canopy at every rib (like a covered wagon), wall posts under their feet, rope lashings,
## a carved boss at the crown and pennant lines across.
static func _hoops(car: Node3D, tent: Node3D) -> void:
	var wood: Material = car.call("_wood", Color(0.36, 0.23, 0.12), 0.9)
	var dark: Material = car.call("_wood", Color(0.24, 0.15, 0.08), 0.9)
	var rope: Material = car.call("_mat", Color(0.55, 0.46, 0.32), 0.95, 0.0)
	var brass: Material = car.call("_brass")
	var pennant_cols: Array = [Color(0.5, 0.2, 0.55), Color(0.72, 0.5, 0.16), Color(0.16, 0.42, 0.5), Color(0.6, 0.18, 0.2)]
	for r in RIB_Z.size():
		var z: float = RIB_Z[r]
		var prev := _surf(-1.0, z, 0.4, 0.0, 0.0)
		for i in range(1, 25):
			var a := -1.0 + 2.0 * float(i) / 24.0
			var p := _surf(a, z, 0.4, 0.0, 0.0)
			car.call("_beam", tent, prev, p, 0.08, 0.12, wood)
			if i % 3 == 0 and i < 24:
				car.call("_torus", tent, p, 0.05, 0.085, rope, Vector3(0.0, 0.0, rad_to_deg(atan2(p.y - prev.y, p.x - prev.x)) + 90.0))
			prev = p
		for sx: float in [-1.0, 1.0]: # tent pole under each foot, on a turned base, with a brass collar
			var x := sx * 4.62
			car.call("_cyl", tent, Vector3(x, 1.52, z), 0.055, 0.07, 3.04, wood, Vector3.ZERO, 10)
			car.call("_cyl", tent, Vector3(x, 0.07, z), 0.1, 0.13, 0.14, dark, Vector3.ZERO, 10)
			car.call("_cyl", tent, Vector3(x, 2.86, z), 0.075, 0.075, 0.08, brass, Vector3.ZERO, 10)
			car.call("_torus", tent, Vector3(x, 1.2, z), 0.05, 0.085, rope)
		var crown := _surf(0.0001, z, 0.46, 0.0, 0.0)
		car.call("_cyl", tent, crown, 0.16, 0.16, 0.1, dark, Vector3(90, 0, 0), 12)
		car.call("_sph", tent, crown + Vector3(0, -0.08, 0), 0.07, brass, 1.0, 10)
		if r % 2 == 1: # pennant line slung under the hoop
			car.call("_pennants", tent, _surf(-0.62, z + 0.08, 0.5, 0.0, 0.0), _surf(0.62, z + 0.08, 0.5, 0.0, 0.0) , 13, 0.3, pennant_cols)

## Dagged valance along both eaves: square tabs with pointed tips in two alternating dyes under a gilt band.
static func _valance(car: Node3D, tent: Node3D) -> void:
	var c1: Color = car.get("tent_valance_color_a")
	var c2: Color = car.get("tent_valance_color_b")
	var drop: float = car.get("tent_valance_drop")
	var gold := Color(0.85, 0.66, 0.25)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z0: float = RIB_Z[0]
	var z1: float = RIB_Z[RIB_Z.size() - 1]
	var n := int(absf(z0 - z1) / 0.5)
	for sx: float in [-1.0, 1.0]:
		var x := sx * (HALF_W - 0.33)
		var top := ARCH_Y + 0.16
		for i in n:
			var za := lerpf(z0, z1, float(i) / float(n))
			var zb := lerpf(z0, z1, float(i + 1) / float(n))
			var lean := sx * -0.05 * sin(float(i) * 1.7) # tabs flare in and out a little
			var col: Color = c1 if i % 2 == 0 else c2
			var a := Vector3(x, top, za)
			var b := Vector3(x, top, zb)
			var c := Vector3(x + lean, top - drop * 0.55, zb)
			var d := Vector3(x + lean, top - drop * 0.55, za)
			var tip := Vector3(x + lean * 1.6, top - drop, (za + zb) * 0.5)
			for v: Vector3 in [a, b, c, a, c, d, d, c, tip]:
				st.set_color(col)
				st.add_vertex(v)
			# gilt band + a bead at the tip
			var g0 := Vector3(x - sx * 0.006, top - 0.03, za)
			var g1 := Vector3(x - sx * 0.006, top - 0.03, zb)
			var g2 := Vector3(x - sx * 0.006, top - 0.09, zb)
			var g3 := Vector3(x - sx * 0.006, top - 0.09, za)
			for v: Vector3 in [g0, g1, g2, g0, g2, g3]:
				st.set_color(gold)
				st.add_vertex(v)
	var m: StandardMaterial3D = car.call("_cloth_mat", Color.WHITE)
	m.vertex_color_use_as_albedo = true
	_commit(st, tent, m, "Valance")
	var brass: Material = car.call("_brass")
	for sx: float in [-1.0, 1.0]:
		for i in n:
			var zc := lerpf(z0, z1, (float(i) + 0.5) / float(n))
			car.call("_sph", tent, Vector3(sx * (HALF_W - 0.33) + sx * -0.08 * sin(float(i) * 1.7), ARCH_Y + 0.16 - drop - 0.03, zc), 0.028, brass, 1.0, 6)

## Dyed tarps slung from hoop to hoop under the canopy, lower than the roof so they read as a second layer.
static func _swags(car: Node3D, tent: Node3D) -> void:
	var dyes: Array = car.get("tent_swag_colors")
	if dyes.is_empty():
		return
	var sag: float = car.get("tent_swag_sag")
	var k := 0
	for bay in RIB_Z.size() - 1:
		var za: float = RIB_Z[bay] - 0.1
		var zb: float = RIB_Z[bay + 1] + 0.1
		# two per bay, on alternating sides of the lantern line, one wide and one narrow
		for side: float in [-1.0, 1.0]:
			var a_in := side * (0.2 + 0.08 * float((bay + k) % 2))
			var a_out := side * (0.48 + 0.1 * float(k % 3))
			var p00 := _surf(a_in, za, 0.5, 0.0, 0.0)
			var p10 := _surf(a_in, zb, 0.5, 0.0, 0.0)
			var p01 := _surf(a_out, za, 0.5, 0.0, 0.0)
			var p11 := _surf(a_out, zb, 0.5, 0.0, 0.0)
			var m: StandardMaterial3D = car.call("_uv_mat", car.call("_canvas_tex", dyes[k % dyes.size()]), 0.95, Color.WHITE)
			car.call("_cloth", tent, p00, p10, p01, p11, sag * (0.85 + 0.3 * fmod(float(k) * 0.37, 1.0)), m, Vector2(2.2, 0.6), 0.04, 16, 6)
			k += 1

# ---------------------------------------------------------------- drapes

## Gathered curtain in the local XY plane of `xf` (folds push along local Z). Top edge runs top_a -> top_b, the hem
## bot_a -> bot_b; `pinch` (0..1 down the cloth) is where a tie-back cinches it to `pinch_w` of its width (1 = no tie).
## arch_top: the top edge follows the canopy hoop instead of a straight line (door flaps).
static func _drape(car: Node3D, tent: Node3D, xf: Transform3D, top_a: Vector2, top_b: Vector2, bot_a: Vector2, bot_b: Vector2, pinch: float, pinch_w: float, col: Color, folds: float, arch_top: bool = false) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nu := 26
	var nv := 16
	var pts: Array = []
	var uvs: Array = []
	for j in nv + 1:
		var t := float(j) / float(nv)
		# width factor: 1 at the top, pinch_w at the tie, back out to the hem
		var w := 1.0
		if pinch_w < 1.0:
			var d := (t - pinch) / (pinch if t < pinch else 1.0 - pinch)
			w = lerpf(pinch_w, 1.0, smoothstep(0.0, 1.0, absf(d)))
		for i in nu + 1:
			var u := float(i) / float(nu)
			var top := top_a.lerp(top_b, u)
			if arch_top:
				var cx := clampf(absf(top.x) / (HALF_W - 0.36), 0.0, 1.0)
				top.y = ARCH_Y + 0.1 + (HEIGHT - 0.2 - ARCH_Y - 0.48) * sin(acos(cx))
			var bot := bot_a.lerp(bot_b, u)
			var mid := (bot_a + bot_b) * 0.5
			var p := top.lerp(bot, t)
			var centre_x := lerpf((top_a.x + top_b.x) * 0.5, mid.x, t)
			p.x = centre_x + (p.x - centre_x) * w
			var depth := 0.07 * sin(u * folds * TAU) * (0.25 + 0.75 * t) * lerpf(1.0, 0.35, 1.0 - w)
			pts.append(xf * Vector3(p.x, p.y, 0.06 + depth))
			uvs.append(Vector2(u * 2.0, t * 2.5))
	_grid(st, pts, uvs, nu, nv)
	var m: StandardMaterial3D = car.call("_uv_mat", car.call("_canvas_tex", col), 0.95, Color.WHITE)
	_commit(st, tent, m, "Drape")
	if pinch_w < 1.0: # tie-back cord with a tassel
		var c := top_a.lerp(top_b, 0.5).lerp(bot_a.lerp(bot_b, 0.5), pinch)
		var wp: Vector3 = xf * Vector3(c.x, c.y, 0.1)
		var cord: Material = car.call("_mat", Color(0.82, 0.64, 0.24), 0.6, 0.3)
		var half := (top_b.x - top_a.x) * pinch_w * 0.5
		var ring: MeshInstance3D = car.call("_torus", tent, wp, absf(half) * 0.85, absf(half) * 0.85 + 0.035, cord)
		ring.global_transform = Transform3D(xf.basis * Basis.from_scale(Vector3(1.0, 1.0, 0.45)), wp)
		car.call("_cyl", tent, wp + Vector3(0, -0.2, 0) + xf.basis.z * 0.1, 0.02, 0.045, 0.2, cord, Vector3.ZERO, 8)

static func _drapes(car: Node3D, tent: Node3D) -> void:
	var dyes: Array = car.get("tent_drape_colors")
	if dyes.is_empty():
		return
	# tie-back curtains on the rib posts that have clear wall beside them: [side, rib z]
	var spots: Array = [[-1.0, 12.5], [1.0, 12.5], [1.0, 7.5], [1.0, -2.5], [-1.0, -12.5], [1.0, -12.5]]
	for k in spots.size():
		var sx: float = spots[k][0]
		var z: float = spots[k][1]
		var xf := Transform3D(Basis(Vector3.UP, -sx * PI * 0.5), Vector3(sx * (HALF_W - 0.34), 0.0, z))
		_drape(car, tent, xf, Vector2(-0.5, ARCH_Y + 0.12), Vector2(0.5, ARCH_Y + 0.12), Vector2(-0.34, 0.12), Vector2(0.34, 0.12), 0.52, 0.34, dyes[k % dyes.size()], 4.0)
	# parted door flaps hung from the last hoop, framing the EXIT gate
	var zf: float = RIB_Z[RIB_Z.size() - 1] + 0.12
	for sx: float in [-1.0, 1.0]:
		var xf := Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, zf))
		_drape(car, tent, xf, Vector2(sx * 4.5, 3.0), Vector2(sx * 0.9, 4.4), Vector2(sx * 4.55, 0.12), Vector2(sx * 2.75, 0.12), 0.6, 0.5, dyes[int(sx > 0.0) % dyes.size()], 5.0, true)

# ---------------------------------------------------------------- tapestry

static func _load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var res := load(path)
		if res is Texture2D:
			return res
	var img := Image.new()
	if FileAccess.file_exists(path) and img.load(ProjectSettings.globalize_path(path)) == OK:
		img.generate_mipmaps()
		return ImageTexture.create_from_image(img)
	return null

## The woven tapestry on the right wall: hangs by cloth loops from a wooden rod on iron brackets, with a soft ripple,
## two candle sconces and a warm light on it.
static func _tapestry(car: Node3D, tent: Node3D) -> void:
	var tex := _load_tex(str(car.get("tapestry_path")))
	if tex == null:
		return
	var w: float = car.get("tapestry_width")
	var h := w * float(tex.get_height()) / float(maxi(tex.get_width(), 1))
	var pos: Vector3 = car.get("tapestry_position")
	var sx := signf(pos.x) if pos.x != 0.0 else 1.0
	var holder := Node3D.new()
	holder.name = "Tapestry"
	holder.transform = Transform3D(Basis(Vector3.UP, -sx * PI * 0.5), pos)
	tent.add_child(holder)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nu := 20
	var nv := 14
	var pts: Array = []
	var uvs: Array = []
	for j in nv + 1:
		var t := float(j) / float(nv)
		for i in nu + 1:
			var u := float(i) / float(nu)
			pts.append(Vector3((u - 0.5) * w, h * 0.5 - t * h, 0.03 + 0.018 * sin(u * 9.0 + t * 2.0) * (0.3 + t)))
			uvs.append(Vector2(u, t))
	_grid(st, pts, uvs, nu, nv)
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.roughness = 0.95
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_commit(st, holder, m, "TapestryCloth")
	var wood: Material = car.call("_wood", Color(0.3, 0.19, 0.1), 0.9)
	var brass: Material = car.call("_brass")
	var iron: Material = car.call("_iron")
	var ry := h * 0.5 + 0.07
	car.call("_cyl", holder, Vector3(0, ry, 0.07), 0.035, 0.035, w + 0.4, wood, Vector3(0, 0, 90), 10)
	for e: float in [-1.0, 1.0]:
		car.call("_sph", holder, Vector3(e * (w * 0.5 + 0.22), ry, 0.07), 0.06, brass, 1.0, 10)
		car.call("_box", holder, Vector3(e * (w * 0.5 + 0.1), ry - 0.02, 0.03), Vector3(0.04, 0.12, 0.1), iron)
		# candle sconce beside the cloth
		var sc := Vector3(e * (w * 0.5 + 0.42), 0.15, 0.0)
		car.call("_box", holder, sc + Vector3(0, 0, 0.02), Vector3(0.1, 0.34, 0.03), iron)
		car.call("_box", holder, sc + Vector3(0, -0.1, 0.115), Vector3(0.025, 0.025, 0.17), iron)
		car.call("_cyl", holder, sc + Vector3(0, -0.08, 0.2), 0.07, 0.04, 0.03, brass, Vector3.ZERO, 10)
		car.call("_cyl", holder, sc + Vector3(0, 0.02, 0.2), 0.022, 0.025, 0.18, car.call("_mat", Color(0.9, 0.86, 0.72), 0.7, 0.0), Vector3.ZERO, 8)
		car.call("_sph", holder, sc + Vector3(0, 0.145, 0.2), 0.022, car.call("_glow", Color(1.0, 0.7, 0.3), 3.0), 1.6, 8)
	var loops := 7
	for i in loops: # cloth loops over the rod
		var lx := (float(i) / float(loops - 1) - 0.5) * (w - 0.24)
		car.call("_box", holder, Vector3(lx, ry - 0.02, 0.07), Vector3(0.1, 0.13, 0.085), car.call("_mat", Color(0.1, 0.13, 0.3), 0.95, 0.0))
	car.call("_light", holder, Vector3(0.0, 0.3, 1.5), Color(1.0, 0.82, 0.6), float(car.get("tapestry_light_energy")), 4.5)
