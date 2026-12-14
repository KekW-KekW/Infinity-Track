extends SceneTree
## Bakes the tiling PBR textures of the Undead Asylum car into res://assets/asylum/tex/ (run once, then import):
##   godot --headless --path . --script res://scripts/tools/bake_asylum_textures.gd
##   godot --headless --path . --import
## ashlar_*  : dressed grey stone (columns, arches, cornices, steps, floor slabs): mottled, pitted, rain-streaked.
## rubble_*  : coursed rubble walling (irregular stones in sunken dark mortar) for the wall faces between the dressed stone.
## clay_*    : wheel-thrown terracotta with grime for the urns and jars.
## Each set: _a (albedo, sRGB), _n (OpenGL normal map), _r (R = ambient occlusion, G = roughness, B = 0).

const OUT := "res://assets/asylum/tex/"

func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_ashlar(1024)
	_rubble(1024)
	_clay(512)
	quit(0)

# ---------------------------------------------------------------- noise helpers

func _noise(size: Vector2i, freq: float, oct: int, seed_v: int, kind: int = FastNoiseLite.TYPE_SIMPLEX_SMOOTH) -> PackedFloat32Array:
	var n := FastNoiseLite.new()
	n.noise_type = kind
	n.frequency = freq
	n.seed = seed_v
	n.fractal_type = FastNoiseLite.FRACTAL_FBM if oct > 1 else FastNoiseLite.FRACTAL_NONE
	n.fractal_octaves = oct
	var img := n.get_seamless_image(size.x, size.y, false, false, 0.1, true)
	return _floats(img)

func _cells(size: Vector2i, freq: float, seed_v: int, ret: int, jitter: float = 1.0) -> PackedFloat32Array:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_CELLULAR
	n.frequency = freq
	n.seed = seed_v
	n.fractal_type = FastNoiseLite.FRACTAL_NONE
	n.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
	n.cellular_return_type = ret
	n.cellular_jitter = jitter
	var img := n.get_seamless_image(size.x, size.y, false, false, 0.1, true)
	return _floats(img)

func _floats(img: Image) -> PackedFloat32Array:
	img.convert(Image.FORMAT_L8)
	var b := img.get_data()
	var out := PackedFloat32Array()
	out.resize(b.size())
	for i in b.size():
		out[i] = b[i] / 255.0
	return out

## Resamples a w x h float field to `size` (used to stretch noise into streaks or squash cells into courses).
func _resample(f: PackedFloat32Array, from: Vector2i, size: Vector2i) -> PackedFloat32Array:
	var img := Image.create_from_data(from.x, from.y, false, Image.FORMAT_RF, f.to_byte_array())
	img.resize(size.x, size.y, Image.INTERPOLATE_BILINEAR)
	return img.get_data().to_float32_array()

func _save_rgb(name: String, s: int, r: PackedFloat32Array, g: PackedFloat32Array, b: PackedFloat32Array) -> void:
	var bytes := PackedByteArray()
	bytes.resize(s * s * 3)
	for i in s * s:
		bytes[i * 3] = int(clampf(r[i], 0.0, 1.0) * 255.0)
		bytes[i * 3 + 1] = int(clampf(g[i], 0.0, 1.0) * 255.0)
		bytes[i * 3 + 2] = int(clampf(b[i], 0.0, 1.0) * 255.0)
	var img := Image.create_from_data(s, s, false, Image.FORMAT_RGB8, bytes)
	img.save_png(OUT + name + ".png")
	print("saved ", name)

## Height field -> tangent-space normal map (wraps at the edges, OpenGL convention).
func _normals(name: String, s: int, h: PackedFloat32Array, strength: float) -> void:
	var r := PackedFloat32Array()
	var g := PackedFloat32Array()
	var b := PackedFloat32Array()
	r.resize(s * s)
	g.resize(s * s)
	b.resize(s * s)
	for y in s:
		var yu := ((y - 1 + s) % s) * s
		var yd := ((y + 1) % s) * s
		for x in s:
			var xl := (x - 1 + s) % s
			var xr := (x + 1) % s
			var dx := (h[y * s + xr] - h[y * s + xl]) * strength
			var dy := (h[yd + x] - h[yu + x]) * strength
			var n := Vector3(-dx, dy, 1.0).normalized()
			var i := y * s + x
			r[i] = n.x * 0.5 + 0.5
			g[i] = n.y * 0.5 + 0.5
			b[i] = n.z * 0.5 + 0.5
	_save_rgb(name, s, r, g, b)

# ---------------------------------------------------------------- dressed stone

func _ashlar(s: int) -> void:
	var sz := Vector2i(s, s)
	var base := _noise(sz, 0.006, 5, 11)
	var mottle := _noise(sz, 0.02, 3, 12)
	var grain := _noise(sz, 0.18, 2, 13)
	var pits := _cells(sz, 0.045, 14, FastNoiseLite.RETURN_DISTANCE, 0.9)
	var pit_sel := _noise(sz, 0.03, 2, 15)
	var streak := _resample(_noise(Vector2i(s, 96), 0.05, 3, 16), Vector2i(s, 96), sz)
	var chips := _cells(sz, 0.012, 17, FastNoiseLite.RETURN_DISTANCE2_SUB, 1.0)
	var h := PackedFloat32Array()
	var ar := PackedFloat32Array()
	var ag := PackedFloat32Array()
	var ab := PackedFloat32Array()
	var ao := PackedFloat32Array()
	var ro := PackedFloat32Array()
	var zero := PackedFloat32Array()
	for arr in [h, ar, ag, ab, ao, ro, zero]:
		arr.resize(s * s)
	for i in s * s:
		# Dark pock-marks where the pit cells are small and the selector allows them (clustered, like weathered limestone).
		var pit := (1.0 - smoothstep(0.0, 0.16, pits[i])) * smoothstep(0.45, 0.7, pit_sel[i])
		var crack := (1.0 - smoothstep(0.0, 0.035, chips[i])) * smoothstep(0.55, 0.75, mottle[i])
		var v := 0.40 + (base[i] - 0.5) * 0.26 + (mottle[i] - 0.5) * 0.12 + (grain[i] - 0.5) * 0.07
		v += (streak[i] - 0.5) * 0.10
		v *= 1.0 - pit * 0.72
		v *= 1.0 - crack * 0.55
		h[i] = base[i] * 0.5 + grain[i] * 0.22 + mottle[i] * 0.2 - pit * 0.55 - crack * 0.35
		# Cool grey with a faint warm cast in the lighter parts.
		ar[i] = v * (1.0 + (mottle[i] - 0.5) * 0.06)
		ag[i] = v * 0.985
		ab[i] = v * (0.96 - (base[i] - 0.5) * 0.05)
		ao[i] = 1.0 - pit * 0.6 - crack * 0.4
		ro[i] = 0.80 + grain[i] * 0.15 - pit * 0.1
	_save_rgb("ashlar_a", s, ar, ag, ab)
	_save_rgb("ashlar_r", s, ao, ro, zero)
	_normals("ashlar_n", s, h, 3.2)

# ---------------------------------------------------------------- rubble walling

## Tileable coursed Voronoi: rows of stones of varying height, varying widths per row, wrapped in both directions.
## Returns [edge distance (F2 - F1, in pixels / s), per-stone value 0..1].
func _coursed(s: int, rows: int, seed_v: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var heights: Array[float] = []
	var tot := 0.0
	for r in rows:
		var hh := rng.randf_range(0.7, 1.35)
		heights.append(hh)
		tot += hh
	var pts: Array = [] # per row: Array of Vector3(x, y, value)
	var y0 := 0.0
	for r in rows:
		var hh: float = heights[r] / tot * s
		var n := rng.randi_range(4, 7)
		var row: Array[Vector3] = []
		var off := rng.randf() * s
		for k in n:
			var x := fposmod(off + (k + rng.randf_range(-0.22, 0.22)) * s / float(n), float(s))
			var y := y0 + hh * (0.5 + rng.randf_range(-0.18, 0.18))
			row.append(Vector3(x, y, rng.randf()))
		pts.append(row)
		y0 += hh
	var edge := PackedFloat32Array()
	var val := PackedFloat32Array()
	edge.resize(s * s)
	val.resize(s * s)
	var row_of := PackedInt32Array()
	row_of.resize(s)
	var acc := 0.0
	var ri := 0
	for y in s:
		while ri < rows - 1 and y > acc + heights[ri] / tot * s:
			acc += heights[ri] / tot * s
			ri += 1
		row_of[y] = ri
	var ky := 1.7 # stones read wider than tall
	for y in s:
		var r0 := row_of[y]
		for x in s:
			var f1 := INF
			var f2 := INF
			var v1 := 0.0
			for dr: int in [-1, 0, 1]:
				var rr: int = (r0 + dr + rows) % rows
				for p: Vector3 in pts[rr]:
					var dx := absf(x - p.x)
					dx = minf(dx, s - dx)
					var dy := absf(y - p.y)
					dy = minf(dy, s - dy)
					var d := sqrt(dx * dx + dy * dy * ky * ky)
					if d < f1:
						f2 = f1
						f1 = d
						v1 = p.z
					elif d < f2:
						f2 = d
			edge[y * s + x] = (f2 - f1) / float(s) * 2.2
			val[y * s + x] = v1
	return [edge, val]

func _rubble(s: int) -> void:
	var sz := Vector2i(s, s)
	var cv := _coursed(s, 9, 21)
	var edge: PackedFloat32Array = cv[0]
	var cell: PackedFloat32Array = cv[1]
	var bump := _noise(sz, 0.03, 4, 22)
	var grain := _noise(sz, 0.2, 2, 23)
	var pits := _cells(sz, 0.05, 24, FastNoiseLite.RETURN_DISTANCE, 0.9)
	var pit_sel := _noise(sz, 0.025, 2, 25)
	var h := PackedFloat32Array()
	var ar := PackedFloat32Array()
	var ag := PackedFloat32Array()
	var ab := PackedFloat32Array()
	var ao := PackedFloat32Array()
	var ro := PackedFloat32Array()
	var zero := PackedFloat32Array()
	for arr in [h, ar, ag, ab, ao, ro, zero]:
		arr.resize(s * s)
	for i in s * s:
		var e := edge[i] + (bump[i] - 0.5) * 0.02
		var mortar := 1.0 - smoothstep(0.012, 0.03, e)
		var dome := smoothstep(0.012, 0.22, e)
		var pit := (1.0 - smoothstep(0.0, 0.14, pits[i])) * 0.8 * smoothstep(0.5, 0.7, pit_sel[i])
		var tone := 0.30 + (cell[i] - 0.5) * 0.16 + (bump[i] - 0.5) * 0.10 + (grain[i] - 0.5) * 0.06
		tone *= 1.0 - pit * 0.6
		var mort_tone := 0.13 + (grain[i] - 0.5) * 0.05
		var v := lerpf(tone, mort_tone, mortar)
		h[i] = dome * 0.75 + bump[i] * 0.2 + grain[i] * 0.08 - pit * 0.3
		var warm := (cell[i] - 0.5) * 0.05
		ar[i] = v * (1.0 + warm)
		ag[i] = v * 0.98
		ab[i] = v * (0.95 - warm)
		ao[i] = lerpf(1.0, 0.35, mortar) - pit * 0.3
		ro[i] = lerpf(0.86, 0.95, mortar) + (grain[i] - 0.5) * 0.08
	_save_rgb("rubble_a", s, ar, ag, ab)
	_save_rgb("rubble_r", s, ao, ro, zero)
	_normals("rubble_n", s, h, 6.0)

# ---------------------------------------------------------------- terracotta

func _clay(s: int) -> void:
	var sz := Vector2i(s, s)
	var bands := _resample(_noise(Vector2i(s, 8), 0.06, 3, 31), Vector2i(s, 8), sz) # varies along U (up the pot), so rings run round it
	var blot := _noise(sz, 0.012, 4, 32)
	var grain := _noise(sz, 0.25, 2, 33)
	var chips := _cells(sz, 0.03, 34, FastNoiseLite.RETURN_DISTANCE, 1.0)
	var h := PackedFloat32Array()
	var ar := PackedFloat32Array()
	var ag := PackedFloat32Array()
	var ab := PackedFloat32Array()
	var ao := PackedFloat32Array()
	var ro := PackedFloat32Array()
	var zero := PackedFloat32Array()
	for arr in [h, ar, ag, ab, ao, ro, zero]:
		arr.resize(s * s)
	for i in s * s:
		var grime := smoothstep(0.5, 0.8, blot[i])
		var chip := (1.0 - smoothstep(0.0, 0.09, chips[i])) * smoothstep(0.55, 0.7, grain[i])
		var v := 0.85 + (bands[i] - 0.5) * 0.22 + (grain[i] - 0.5) * 0.08
		ar[i] = (0.50 * v) * (1.0 - grime * 0.55) + chip * 0.12
		ag[i] = (0.30 * v) * (1.0 - grime * 0.6) + chip * 0.10
		ab[i] = (0.20 * v) * (1.0 - grime * 0.6) + chip * 0.08
		h[i] = bands[i] * 0.35 + grain[i] * 0.1 - chip * 0.4
		ao[i] = 1.0 - chip * 0.3 - grime * 0.15
		ro[i] = 0.72 + grime * 0.2 + (grain[i] - 0.5) * 0.08
	_save_rgb("clay_a", s, ar, ag, ab)
	_save_rgb("clay_r", s, ao, ro, zero)
	_normals("clay_n", s, h, 2.0)
