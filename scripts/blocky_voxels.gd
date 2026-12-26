extends RefCounted
## Blocky Car (blocky_car_1) voxel world: a 1 m block grid (hall-local metres) meshed face by face with per-corner ambient
## occlusion, plus free "detail boxes" (roof courses, steps, fences, bars, lanterns) and crossed plant cards, all drawn with one
## pixel-tile shader (Texture2DArray from blocky_textures.gd, nearest filtering, pixel normal maps). Geometry is cut into chunks
## (village / underkeep, 13 x 12 m) so the camera and shadow passes can cull it. Collision: greedy-merged boxes for the grid,
## boxes for solid details, sloped boxes for every stair (player.gd has no step-up). Walking enemies ask ground() / can_stand().

const Tex := preload("res://scripts/blocky_textures.gd")

## Grid extent: cells x -13..12, y -14..9, z -56..15 (cell = its min corner).
const X0 := -13
const Y0 := -14
const Z0 := -56
const NX := 26
const NY := 24
const NZ := 72
const CHUNK_X := 13
const CHUNK_Z := 12
## Faces / details below this height belong to the underkeep (lit by its own lights).
const LEVEL_SPLIT := -1.99
const VIS_VILLAGE := 1 << 2
const VIS_UNDER := 1 << 3

# Block ids.
const AIR := 0
const GRASS := 1
const DIRT := 2
const PATH := 3
const FARMLAND := 4
const COBBLE := 5
const STONE := 6
const GRAVEL := 7
const PLANK := 8
const PLANK_DARK := 9
const LOG := 10
const PLASTER := 11
const BRICK := 12
const MOSSY := 13
const CRACKED := 14
const CHISELED := 15
const SMOOTH := 16
const BASALT := 17
const RUNE := 18
const BOOKSHELF := 19
const CRATE := 20
const BARREL := 21
const HAY := 22
const METAL := 23
const DOOR_BOT := 24
const DOOR_TOP := 25
const WINDOW := 26
const FURNACE := 27
const TRENCH_BED := 28
const CEIL_BRICK := 29
const METAL_DARK := 30
const MOSS := 31
const WATER := 250
const BARRIER := 251

## [top, side, bottom] tiles per block id.
var TILES := {
	GRASS: [Tex.GRASS_TOP, Tex.GRASS_SIDE, Tex.DIRT],
	DIRT: [Tex.DIRT, Tex.DIRT, Tex.DIRT],
	PATH: [Tex.PATH, Tex.DIRT, Tex.DIRT],
	FARMLAND: [Tex.FARMLAND, Tex.DIRT, Tex.DIRT],
	COBBLE: [Tex.COBBLE, Tex.COBBLE, Tex.COBBLE],
	STONE: [Tex.STONE, Tex.STONE, Tex.STONE],
	GRAVEL: [Tex.GRAVEL, Tex.GRAVEL, Tex.GRAVEL],
	PLANK: [Tex.PLANK, Tex.PLANK, Tex.PLANK],
	PLANK_DARK: [Tex.PLANK_DARK, Tex.PLANK_DARK, Tex.PLANK_DARK],
	LOG: [Tex.LOG_TOP, Tex.LOG_SIDE, Tex.LOG_TOP],
	PLASTER: [Tex.PLASTER, Tex.PLASTER, Tex.PLASTER],
	BRICK: [Tex.STONE_BRICK, Tex.STONE_BRICK, Tex.STONE_BRICK],
	MOSSY: [Tex.MOSSY_BRICK, Tex.MOSSY_BRICK, Tex.MOSSY_BRICK],
	CRACKED: [Tex.CRACKED_BRICK, Tex.CRACKED_BRICK, Tex.CRACKED_BRICK],
	CHISELED: [Tex.SMOOTH_STONE, Tex.CHISELED, Tex.SMOOTH_STONE],
	SMOOTH: [Tex.SMOOTH_STONE, Tex.SMOOTH_STONE, Tex.SMOOTH_STONE],
	BASALT: [Tex.BASALT, Tex.BASALT, Tex.BASALT],
	RUNE: [Tex.BASALT, Tex.RUNE, Tex.BASALT],
	BOOKSHELF: [Tex.PLANK_DARK, Tex.BOOKSHELF, Tex.PLANK_DARK],
	CRATE: [Tex.CRATE, Tex.CRATE, Tex.CRATE],
	BARREL: [Tex.BARREL_TOP, Tex.BARREL_SIDE, Tex.BARREL_TOP],
	HAY: [Tex.HAY_TOP, Tex.HAY_SIDE, Tex.HAY_TOP],
	METAL: [Tex.METAL, Tex.METAL, Tex.METAL],
	METAL_DARK: [Tex.METAL_DARK, Tex.METAL_DARK, Tex.METAL_DARK],
	DOOR_BOT: [Tex.PLANK, Tex.DOOR_BOT, Tex.PLANK],
	DOOR_TOP: [Tex.PLANK, Tex.DOOR_TOP, Tex.PLANK],
	WINDOW: [Tex.PLANK, Tex.WINDOW, Tex.PLANK],
	FURNACE: [Tex.COBBLE, Tex.FURNACE, Tex.COBBLE],
	TRENCH_BED: [Tex.GRAVEL, Tex.STONE_BRICK, Tex.STONE_BRICK],
	CEIL_BRICK: [Tex.DIRT, Tex.STONE_BRICK, Tex.STONE_BRICK],
	MOSS: [Tex.MOSS, Tex.MOSSY_BRICK, Tex.STONE_BRICK],
}
## Blocks whose side tile only belongs on one face (doors, windows, furnace): the other sides use the top tile's material.
const FRONT_ONLY := [DOOR_BOT, DOOR_TOP, WINDOW, FURNACE]

class Buf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var t := PackedFloat32Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()

	func quad(p: Array, nrm: Vector3, tan: Vector3, uvs: Array, layer: int, cols: Array, flip: bool) -> void:
		var base := v.size()
		for k in 4:
			v.append(p[k])
			n.append(nrm)
			t.append(tan.x)
			t.append(tan.y)
			t.append(tan.z)
			t.append(1.0)
			c.append(cols[k])
			uv.append(uvs[k])
			uv2.append(Vector2(float(layer), 0.0))
		if flip:
			idx.append_array(PackedInt32Array([base, base + 1, base + 3, base + 1, base + 2, base + 3]))
		else:
			idx.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))

	func empty() -> bool:
		return v.is_empty()

	func commit(mesh: ArrayMesh, mat: Material) -> void:
		if v.is_empty():
			return
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = n
		arrays[Mesh.ARRAY_TANGENT] = t
		arrays[Mesh.ARRAY_COLOR] = c
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_TEX_UV2] = uv2
		arrays[Mesh.ARRAY_INDEX] = idx
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)

var cells := PackedByteArray()
var tex: Tex
var opaque_mat: ShaderMaterial
var cutout_mat: ShaderMaterial
var water_mat: ShaderMaterial
## chunk key -> [opaque Buf, cutout Buf]
var _chunks := {}
var _water := Buf.new()
## Collision: [Transform3D, Vector3 size] per box.
var _solids: Array = []
## Walkable detail tops (bridges, altar tiers): {r: Rect2, top: float}; ramps: {r, axis (0 = x, 1 = z), h0, h1, s0, s1}.
var _walks: Array = []
var _ramps: Array = []
## Solid detail boxes that are not walkable (stalls, crates, posts, the gate): [Transform3D, size]; indexed per 0.5 m column so
## walking mobs steer round them (prop_blocked).
var _props: Array = []
var _prop_index := {}
var _rng := RandomNumberGenerator.new()

func _init() -> void:
	cells.resize(NX * NY * NZ)
	_rng.seed = 424242
	tex = Tex.new()
	tex.build()
	opaque_mat = _make_mat(false)
	cutout_mat = _make_mat(true)
	water_mat = _make_water_mat()

# ---------------------------------------------------------------- materials

func _make_mat(cutout: bool) -> ShaderMaterial:
	var sh := Shader.new()
	var modes := "blend_mix, depth_draw_opaque, diffuse_burley, specular_schlick_ggx"
	modes += ", cull_disabled" if cutout else ", cull_back"
	sh.code = "shader_type spatial;\nrender_mode " + modes + ";\n" + """
uniform sampler2DArray albedo_tex : source_color, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray normal_tex : hint_normal, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform float rough_t[64];
uniform float metal_t[64];
uniform float emis_t[64];
uniform float normal_depth = 1.0;
uniform float sway = 0.0;
varying flat int layer;
void vertex() {
	layer = int(UV2.x + 0.5);
	if (sway > 0.0) {
		vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float top = 1.0 - clamp(UV.y, 0.0, 1.0);
		VERTEX.x += sin(TIME * 1.7 + wp.x * 0.9 + wp.z * 0.6) * sway * top;
		VERTEX.z += cos(TIME * 1.3 + wp.z * 0.8) * sway * 0.6 * top;
	}
}
void fragment() {
	vec2 g = UV;
	vec3 p = vec3(fract(g), float(layer));
	vec4 a = textureGrad(albedo_tex, p, dFdx(g), dFdy(g));
	vec3 nm = textureGrad(normal_tex, p, dFdx(g), dFdy(g)).rgb;
	vec3 col = a.rgb * COLOR.rgb;
	ALBEDO = col;
	ROUGHNESS = rough_t[layer];
	METALLIC = metal_t[layer];
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = normal_depth;
""" + ("""	ALPHA = a.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
""" if cutout else """	EMISSION = col * emis_t[layer] * (1.0 - a.a);
}
""")
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("albedo_tex", tex.albedo_array)
	m.set_shader_parameter("normal_tex", tex.normal_array)
	m.set_shader_parameter("rough_t", _pad(tex.rough))
	m.set_shader_parameter("metal_t", _pad(tex.metal))
	m.set_shader_parameter("emis_t", _pad(tex.emis))
	m.set_shader_parameter("normal_depth", 0.0 if cutout else 1.0)
	m.set_shader_parameter("sway", 0.06 if cutout else 0.0)
	return m

func _pad(a: PackedFloat32Array) -> PackedFloat32Array:
	var o := a.duplicate()
	o.resize(64)
	return o

func _make_water_mat() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, specular_schlick_ggx;
uniform vec3 deep = vec3(0.06, 0.2, 0.34);
uniform vec3 shallow = vec3(0.18, 0.45, 0.62);
void fragment() {
	vec2 w = floor(UV * 16.0) / 16.0;
	float r = sin(w.x * 9.0 + TIME * 1.6) * 0.5 + sin(w.y * 11.0 - TIME * 1.2) * 0.5;
	float sparkle = step(0.93, fract(sin(dot(floor(UV * 16.0) + floor(TIME * 2.0), vec2(12.9898, 78.233))) * 43758.5453));
	ALBEDO = mix(deep, shallow, 0.5 + 0.25 * r) + vec3(sparkle * 0.25);
	ROUGHNESS = 0.08;
	METALLIC = 0.0;
	SPECULAR = 0.7;
	ALPHA = 0.82;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	return m

# ---------------------------------------------------------------- grid access (world integer coords = cell min corner)

func _i(x: int, y: int, z: int) -> int:
	return ((y - Y0) * NZ + (z - Z0)) * NX + (x - X0)

func inside(x: int, y: int, z: int) -> bool:
	return x >= X0 and x < X0 + NX and y >= Y0 and y < Y0 + NY and z >= Z0 and z < Z0 + NZ

func set_b(x: int, y: int, z: int, b: int) -> void:
	if inside(x, y, z):
		cells[_i(x, y, z)] = b

func get_b(x: int, y: int, z: int) -> int:
	if not inside(x, y, z):
		return STONE
	return cells[_i(x, y, z)]

## Fills cells x0..x1, y0..y1, z0..z1 (all inclusive).
func fill(x0: int, y0: int, z0: int, x1: int, y1: int, z1: int, b: int) -> void:
	for y in range(mini(y0, y1), maxi(y0, y1) + 1):
		for z in range(mini(z0, z1), maxi(z0, z1) + 1):
			for x in range(mini(x0, x1), maxi(x0, x1) + 1):
				set_b(x, y, z, b)

## Like fill() but only replaces air.
func fill_air(x0: int, y0: int, z0: int, x1: int, y1: int, z1: int, b: int) -> void:
	for y in range(mini(y0, y1), maxi(y0, y1) + 1):
		for z in range(mini(z0, z1), maxi(z0, z1) + 1):
			for x in range(mini(x0, x1), maxi(x0, x1) + 1):
				if get_b(x, y, z) == AIR:
					set_b(x, y, z, b)

func opaque(b: int) -> bool:
	return b != AIR and b != WATER and b != BARRIER

func is_opaque_at(x: int, y: int, z: int) -> bool:
	return opaque(get_b(x, y, z))

# ---------------------------------------------------------------- chunk buffers

func _buf(center: Vector3, cutout: bool) -> Buf:
	var cx := clampi(floori((center.x - X0) / CHUNK_X), 0, 1)
	var cz := clampi(floori((center.z - Z0) / CHUNK_Z), 0, 5)
	var lv := 0 if center.y <= LEVEL_SPLIT else 1
	var key := (lv * 10 + cz) * 10 + cx
	if not _chunks.has(key):
		_chunks[key] = [Buf.new(), Buf.new()]
	return _chunks[key][1 if cutout else 0]

func _hash3(x: int, y: int, z: int) -> int:
	var h := (x * 73856093) ^ (y * 19349663) ^ (z * 83492791)
	return absi(h)

# ---------------------------------------------------------------- voxel mesher

const _DIRS := [
	[Vector3i(1, 0, 0), Vector3i(0, 0, -1), Vector3i(0, -1, 0)],
	[Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, -1, 0)],
	[Vector3i(0, 1, 0), Vector3i(1, 0, 0), Vector3i(0, 0, 1)],
	[Vector3i(0, -1, 0), Vector3i(1, 0, 0), Vector3i(0, 0, -1)],
	[Vector3i(0, 0, 1), Vector3i(1, 0, 0), Vector3i(0, -1, 0)],
	[Vector3i(0, 0, -1), Vector3i(-1, 0, 0), Vector3i(0, -1, 0)],
]
const _AO := [0.42, 0.6, 0.8, 1.0]

## Optional per-block facing for FRONT_ONLY blocks: cell index -> dir index (0..5 in _DIRS order).
var front_dir := {}

func mesh_grid() -> void:
	for y in range(Y0, Y0 + NY):
		for z in range(Z0, Z0 + NZ):
			for x in range(X0, X0 + NX):
				var b: int = cells[_i(x, y, z)]
				if b == AIR or b == BARRIER:
					continue
				if b == WATER:
					if get_b(x, y + 1, z) != WATER:
						_water_top(x, y, z)
					continue
				var tiles: Array = TILES.get(b, [Tex.STONE, Tex.STONE, Tex.STONE])
				for d in 6:
					var dn: Vector3i = _DIRS[d][0]
					var nb := get_b(x + dn.x, y + dn.y, z + dn.z)
					if opaque(nb):
						continue
					var tile: int = tiles[0] if d == 2 else (tiles[2] if d == 3 else tiles[1])
					if FRONT_ONLY.has(b) and d != 2 and d != 3:
						var fd: int = front_dir.get(_i(x, y, z), -1)
						if fd != -1 and fd != d:
							tile = tiles[0]
					_voxel_face(x, y, z, d, tile, b)

func _voxel_face(x: int, y: int, z: int, d: int, tile: int, b: int) -> void:
	var dn: Vector3i = _DIRS[d][0]
	var du: Vector3i = _DIRS[d][1]
	var dv: Vector3i = _DIRS[d][2]
	var N := Vector3(dn)
	var U := Vector3(du)
	var V := Vector3(dv)
	var c := Vector3(x + 0.5, y + 0.5, z + 0.5) + N * 0.5
	var q := Vector3i(x, y, z) + dn
	var ao := []
	var signs := [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1)]
	for s in signs:
		var su: Vector3i = du * s.x
		var sv: Vector3i = dv * s.y
		var s1 := 1 if is_opaque_at(q.x + su.x, q.y + su.y, q.z + su.z) else 0
		var s2 := 1 if is_opaque_at(q.x + sv.x, q.y + sv.y, q.z + sv.z) else 0
		var cc := 1 if is_opaque_at(q.x + su.x + sv.x, q.y + su.y + sv.y, q.z + su.z + sv.z) else 0
		var lvl := 0 if (s1 == 1 and s2 == 1) else 3 - (s1 + s2 + cc)
		ao.append(lvl)
	var tint := _block_tint(b, x, y, z, d)
	var cols := []
	for k in 4:
		var a: float = _AO[ao[k]]
		cols.append(Color(tint.r * a, tint.g * a, tint.b * a, 1.0))
	var pts := [c - U * 0.5 - V * 0.5, c + U * 0.5 - V * 0.5, c + U * 0.5 + V * 0.5, c - U * 0.5 + V * 0.5]
	var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	# Rotate / mirror top tiles of natural blocks so the ground doesn't repeat.
	if d == 2 and (b == GRASS or b == DIRT or b == GRAVEL or b == COBBLE or b == STONE or b == PATH):
		var h := _hash3(x, y, z)
		var r := h % 4
		for k in r:
			uvs = [uvs[3], uvs[0], uvs[1], uvs[2]]
	var flip: bool = ao[0] + ao[2] < ao[1] + ao[3]
	_buf(c, false).quad(pts, N, U, uvs, tile, cols, flip)

func _block_tint(b: int, x: int, y: int, z: int, d: int) -> Color:
	var h := _hash3(x, y, z)
	var j := float(h % 17) / 17.0 - 0.5
	match b:
		GRASS:
			if d == 2:
				return Color(1.0 + j * 0.08, 1.0 + j * 0.1, 1.0 + j * 0.04)
			return Color(1, 1, 1)
		BRICK, MOSSY, CRACKED, COBBLE, STONE, CEIL_BRICK:
			return Color(1.0 + j * 0.08, 1.0 + j * 0.08, 1.0 + j * 0.09)
		PLANK, PLANK_DARK, PLASTER:
			return Color(1.0 + j * 0.05, 1.0 + j * 0.05, 1.0 + j * 0.04)
		_:
			return Color(1, 1, 1)

func _water_top(x: int, y: int, z: int) -> void:
	var yy := y + 0.62
	var pts := [Vector3(x, yy, z), Vector3(x + 1, yy, z), Vector3(x + 1, yy, z + 1), Vector3(x, yy, z + 1)]
	var uvs := [Vector2(x, z), Vector2(x + 1, z), Vector2(x + 1, z + 1), Vector2(x, z + 1)]
	var col := Color(1, 1, 1)
	_water.quad(pts, Vector3.UP, Vector3.RIGHT, uvs, 0, [col, col, col, col], false)

# ---------------------------------------------------------------- detail boxes

## A free box. tiles: int (all faces), [top, side, bottom] or [+x, -x, +y, -y, +z, -z].
## opts: solid (collision), fit (one tile per face), tint (Color), basis (rotation), walk (register top as walkable),
## barrier (mark the cells it covers as walk-blocking), target (Buf, e.g. a lantern mesh), shade (grounding gradient, default on).
func box(center: Vector3, size: Vector3, tiles, opts: Dictionary = {}) -> void:
	var t6: Array
	if tiles is int:
		t6 = [tiles, tiles, tiles, tiles, tiles, tiles]
	elif (tiles as Array).size() == 3:
		t6 = [tiles[1], tiles[1], tiles[0], tiles[2], tiles[1], tiles[1]]
	else:
		t6 = tiles
	var basis: Basis = opts.get("basis", Basis.IDENTITY)
	var fit: bool = opts.get("fit", false)
	var tint: Color = opts.get("tint", Color(1, 1, 1))
	var shade: bool = opts.get("shade", true)
	var target: Buf = opts.get("target", null)
	var uv_scale: float = opts.get("uv_scale", 1.0)
	var aligned := basis.is_equal_approx(Basis.IDENTITY)
	var hs := size * 0.5
	for d in 6:
		var dn: Vector3i = _DIRS[d][0]
		var du: Vector3i = _DIRS[d][1]
		var dv: Vector3i = _DIRS[d][2]
		var N := Vector3(dn)
		var U := Vector3(du)
		var V := Vector3(dv)
		var fc := N * hs
		var eu := (U * hs).abs()
		var ev := (V * hs).abs()
		var hu := eu.x + eu.y + eu.z
		var hv := ev.x + ev.y + ev.z
		var local := [fc - U * hu - V * hv, fc + U * hu - V * hv, fc + U * hu + V * hv, fc - U * hu + V * hv]
		var pts := []
		var uvs := []
		for k in 4:
			var lp: Vector3 = local[k]
			var wp: Vector3 = center + basis * lp
			pts.append(wp)
			if fit:
				uvs.append([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)][k])
			else:
				var ref: Vector3 = wp if aligned else lp
				uvs.append(Vector2(ref.dot(U), ref.dot(V)) * uv_scale)
		var cols := []
		for k in 4:
			var f := 1.0
			if shade:
				if d == 3:
					f = 0.55
				elif d != 2:
					var lp2: Vector3 = local[k]
					f = 0.78 if lp2.y < 0.0 and size.y > 0.3 else 1.0
			cols.append(Color(tint.r * f, tint.g * f, tint.b * f, 1.0))
		var nw := (basis * N).normalized()
		var tw := (basis * U).normalized()
		var b: Buf = target if target != null else _buf(center + nw * 0.01, false)
		b.quad(pts, nw, tw, uvs, t6[d], cols, false)
	if opts.get("solid", false):
		_solids.append([Transform3D(basis, center), size])
		if not opts.get("walk", false):
			_props.append([Transform3D(basis, center), size])
	if opts.get("walk", false):
		_walks.append({"r": Rect2(center.x - hs.x, center.z - hs.z, size.x, size.z), "top": center.y + hs.y})
	if opts.get("barrier", false):
		for x in range(floori(center.x - hs.x + 0.05), floori(center.x + hs.x - 0.05) + 1):
			for z in range(floori(center.z - hs.z + 0.05), floori(center.z + hs.z - 0.05) + 1):
				for y in range(floori(center.y - hs.y + 0.05), floori(center.y + hs.y - 0.05) + 1):
					if get_b(x, y, z) == AIR:
						set_b(x, y, z, BARRIER)

## Axis-aligned box from two corners.
func box_ab(a: Vector3, b: Vector3, tiles, opts: Dictionary = {}) -> void:
	var lo := Vector3(minf(a.x, b.x), minf(a.y, b.y), minf(a.z, b.z))
	var hi := Vector3(maxf(a.x, b.x), maxf(a.y, b.y), maxf(a.z, b.z))
	box((lo + hi) * 0.5, hi - lo, tiles, opts)

## Two crossed plant cards standing on `base` (cutout tile).
func plant(base: Vector3, height: float, width: float, tile: int, tint: Color = Color(1, 1, 1)) -> void:
	var b := _buf(base + Vector3(0, 0.1, 0), true)
	var h := _hash3(int(base.x * 7.0), int(base.y * 3.0), int(base.z * 7.0))
	var a0 := 0.785 + float(h % 7) * 0.05
	for k in 2:
		var ang := a0 + k * PI * 0.5
		var dir := Vector3(cos(ang), 0, sin(ang)) * width * 0.5
		var pts := [base - dir + Vector3(0, height, 0), base + dir + Vector3(0, height, 0), base + dir, base - dir]
		var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		var cols := [tint, tint, tint * 0.7, tint * 0.7]
		b.quad(pts, Vector3.UP, dir.normalized(), uvs, tile, cols, false)

## A stair ramp for collision and walking enemies; heights run linearly from h_lo (at the low coordinate of `axis`) to h_hi.
## rect covers x0..x1, z0..z1 in metres; the collision is a sloped slab whose top face is the ramp.
func ramp(x0: float, z0: float, x1: float, z1: float, axis: int, h_lo: float, h_hi: float) -> void:
	var r := Rect2(minf(x0, x1), minf(z0, z1), absf(x1 - x0), absf(z1 - z0))
	_ramps.append({"r": r, "axis": axis, "h0": h_lo, "h1": h_hi})
	var run := r.size.y if axis == 1 else r.size.x
	var width := r.size.x if axis == 1 else r.size.y
	var rise := h_hi - h_lo
	var length := sqrt(run * run + rise * rise)
	var th := 0.6
	var ang := atan2(rise, run)
	var basis: Basis
	if axis == 1:
		basis = Basis(Vector3.RIGHT, -ang)
	else:
		basis = Basis(Vector3.BACK, ang)
	var mid := Vector3(r.get_center().x, (h_lo + h_hi) * 0.5, r.get_center().y)
	var up := basis * Vector3.UP
	# The 0.4 m of extra length all goes past the LOW end (buried in the lower floor). Extending the high end too made the slab
	# poke up above the upper floor's edge: a ledge the player's flat-bottomed collider could not walk over.
	var upslope := basis * (Vector3.BACK if axis == 1 else Vector3.RIGHT)
	if upslope.y < 0.0:
		upslope = -upslope
	var center := mid - up * th * 0.5 - upslope * 0.2
	var size := Vector3(width, th, length + 0.4) if axis == 1 else Vector3(length + 0.4, th, width)
	_solids.append([Transform3D(basis, center), size])

## Visual stairs + matching ramp. Steps of `step_h` climbing from (start, h0) to (end, h1) along axis (0 = x, 1 = z);
## the band spans `w0..w1` across. The ramp passes through the risers' midpoints so feet never sink more than half a step.
func stairs(axis: int, start: float, end: float, w0: float, w1: float, h0: float, h1: float, step_h: float, tiles, fill_down_to: float, opts: Dictionary = {}, mass_solid: bool = false) -> void:
	var n := maxi(int(round(absf(h1 - h0) / step_h)), 1)
	var sh := (h1 - h0) / float(n)
	var dir := signf(end - start)
	var depth := absf(end - start) / float(n)
	# Step k spans start + dir*depth*[k, k+1] with its top at h0 + sh*(k+1) (going down, the last step is the lower floor).
	for k in n:
		var s_a := start + dir * depth * k
		var s_b := start + dir * depth * (k + 1)
		var top := h0 + sh * (k + 1)
		var lo := minf(fill_down_to, top - 0.25)
		if axis == 1:
			box_ab(Vector3(w0, lo, s_a), Vector3(w1, top, s_b), tiles, opts)
		else:
			box_ab(Vector3(s_a, lo, w0), Vector3(s_b, top, w1), tiles, opts)
		# Optional solid body under the steps (kept 0.3 m below the ramp so it never makes a lip to walk into).
		if mass_solid and top - 0.3 > lo + 0.1:
			var a := Vector3(w0, lo, s_a) if axis == 1 else Vector3(s_a, lo, w0)
			var b := Vector3(w1, top - 0.3, s_b) if axis == 1 else Vector3(s_b, top - 0.3, w1)
			var mn := Vector3(minf(a.x, b.x), minf(a.y, b.y), minf(a.z, b.z))
			var mx := Vector3(maxf(a.x, b.x), maxf(a.y, b.y), maxf(a.z, b.z))
			_solids.append([Transform3D(Basis.IDENTITY, (mn + mx) * 0.5), mx - mn])
			_props.append([Transform3D(Basis.IDENTITY, (mn + mx) * 0.5), mx - mn])
	# Ramp through the risers' midpoints at its low end; its high end meets the upper floor's edge flush (going down that edge is
	# `start`, going up it is `end`), so there is no step or lip where the stair joins the upper floor.
	var s_a2 := start - dir * depth * 0.5
	var s_b2 := start + dir * depth * (n - 0.5)
	if h1 < h0:
		s_a2 = start
	else:
		s_b2 = end
	var r_lo := h0 if s_a2 < s_b2 else h1
	var r_hi := h1 if s_a2 < s_b2 else h0
	if axis == 1:
		ramp(w0, minf(s_a2, s_b2), w1, maxf(s_a2, s_b2), 1, r_lo, r_hi)
	else:
		ramp(minf(s_a2, s_b2), w0, maxf(s_a2, s_b2), w1, 0, r_lo, r_hi)

# ---------------------------------------------------------------- queries (hall-local metres)

## Highest walkable surface under (x, z) at or below y_ref + reach; -1e9 when none.
func ground(x: float, z: float, y_ref: float, reach: float = 0.65) -> float:
	var top := -1.0e9
	var ix := floori(x)
	var iz := floori(z)
	var cap := y_ref + reach
	if ix >= X0 and ix < X0 + NX and iz >= Z0 and iz < Z0 + NZ:
		var iy := mini(floori(cap) - 1, Y0 + NY - 1)
		while iy >= Y0:
			var b: int = cells[_i(ix, iy, iz)]
			if opaque(b):
				top = float(iy + 1)
				break
			iy -= 1
	for w in _walks:
		var r: Rect2 = w["r"]
		var t: float = w["top"]
		if t <= cap and t > top and r.has_point(Vector2(x, z)):
			top = t
	for rp in _ramps:
		var r2: Rect2 = rp["r"]
		if not r2.has_point(Vector2(x, z)):
			continue
		var f := (z - r2.position.y) / maxf(r2.size.y, 0.001) if int(rp["axis"]) == 1 else (x - r2.position.x) / maxf(r2.size.x, 0.001)
		var h := lerpf(float(rp["h0"]), float(rp["h1"]), clampf(f, 0.0, 1.0))
		if h <= cap + 0.35 and h > top:
			top = h
	return top

func _prop_key(ix: int, iz: int) -> int:
	return (ix + 128) * 1024 + (iz + 256)

func _index_props() -> void:
	_prop_index.clear()
	for p in _props:
		var xf: Transform3D = p[0]
		var sz: Vector3 = p[1]
		var bb: AABB = xf * AABB(-sz * 0.5, sz)
		if bb.size.y < 0.2:
			continue
		var span := Vector2(bb.position.y, bb.end.y)
		for ix in range(floori(bb.position.x * 2.0), floori(bb.end.x * 2.0 - 0.001) + 1):
			for iz in range(floori(bb.position.z * 2.0), floori(bb.end.z * 2.0 - 0.001) + 1):
				var k := _prop_key(ix, iz)
				if _prop_index.has(k):
					(_prop_index[k] as Array).append(span)
				else:
					_prop_index[k] = [span]

## True when a solid prop stands in the 0.5 m column at (x, z) between knee and head height of feet `feet`.
func prop_blocked(x: float, z: float, feet: float) -> bool:
	var k := _prop_key(floori(x * 2.0), floori(z * 2.0))
	if not _prop_index.has(k):
		return false
	for sp in _prop_index[k]:
		var span: Vector2 = sp
		if span.y > feet + 0.45 and span.x < feet + 1.7:
			return true
	return false

## True when a body standing with feet at y could occupy (x, z): no block, barrier or water at body height.
func body_free(x: float, z: float, feet: float) -> bool:
	var ix := floori(x)
	var iz := floori(z)
	for yy in [feet + 0.75, feet + 1.45]:
		var b := get_b(ix, floori(yy), iz)
		if b != AIR and b != WATER:
			return false
	var bw := get_b(ix, floori(feet + 0.15), iz)
	if bw == WATER or bw == BARRIER:
		return false
	return true

# ---------------------------------------------------------------- build nodes

func build(parent: Node3D) -> void:
	mesh_grid()
	_index_props()
	for key in _chunks:
		var pair: Array = _chunks[key]
		var lv := int(key / 100)
		var mesh := ArrayMesh.new()
		(pair[0] as Buf).commit(mesh, opaque_mat)
		(pair[1] as Buf).commit(mesh, cutout_mat)
		if mesh.get_surface_count() == 0:
			continue
		var mi := MeshInstance3D.new()
		mi.name = "Chunk%d" % key
		mi.mesh = mesh
		mi.layers = VIS_UNDER if lv == 0 else VIS_VILLAGE
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		parent.add_child(mi)
	if not _water.empty():
		var wm := ArrayMesh.new()
		_water.commit(wm, water_mat)
		var wmi := MeshInstance3D.new()
		wmi.name = "Water"
		wmi.mesh = wm
		wmi.layers = VIS_VILLAGE
		wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(wmi)
	_build_collision(parent)

func _build_collision(parent: Node3D) -> void:
	var body := StaticBody3D.new()
	body.name = "BlockyCollision"
	parent.add_child(body)
	var boxes := _greedy_boxes()
	for bx in boxes:
		_solids.append(bx)
	for s in _solids:
		var xf: Transform3D = s[0]
		var size: Vector3 = s[1]
		var shape := BoxShape3D.new()
		shape.size = size
		var owner_id := body.create_shape_owner(body)
		body.shape_owner_add_shape(owner_id, shape)
		body.shape_owner_set_transform(owner_id, xf)

## Greedy rectangles of solid cells per layer, then merged upward where a rectangle repeats.
func _greedy_boxes() -> Array:
	var out: Array = []
	var open := {} # "x0,z0,x1,z1" -> y0 of a box still growing
	var prev := {}
	for y in range(Y0, Y0 + NY):
		var used := PackedByteArray()
		used.resize(NX * NZ)
		var rects := {}
		for z in range(Z0, Z0 + NZ):
			for x in range(X0, X0 + NX):
				var li := (z - Z0) * NX + (x - X0)
				if used[li] == 1 or not opaque(cells[_i(x, y, z)]):
					continue
				var x1 := x
				while x1 + 1 < X0 + NX and used[(z - Z0) * NX + (x1 + 1 - X0)] == 0 and opaque(cells[_i(x1 + 1, y, z)]):
					x1 += 1
				var z1 := z
				var grow := true
				while grow and z1 + 1 < Z0 + NZ:
					for xx in range(x, x1 + 1):
						if used[(z1 + 1 - Z0) * NX + (xx - X0)] == 1 or not opaque(cells[_i(xx, y, z1 + 1)]):
							grow = false
							break
					if grow:
						z1 += 1
				for zz in range(z, z1 + 1):
					for xx in range(x, x1 + 1):
						used[(zz - Z0) * NX + (xx - X0)] = 1
				var key := "%d,%d,%d,%d" % [x, z, x1, z1]
				rects[key] = open.get(key, y) if prev.has(key) else y
		# close boxes that did not continue
		for key in prev:
			if not rects.has(key):
				out.append(_rect_box(key, int(prev[key]), y))
		prev = rects
		open = rects
	for key in prev:
		out.append(_rect_box(key, int(prev[key]), Y0 + NY))
	return out

func _rect_box(key: String, y0: int, y1: int) -> Array:
	var p := key.split(",")
	var x0 := int(p[0])
	var z0 := int(p[1])
	var x1 := int(p[2]) + 1
	var z1 := int(p[3]) + 1
	var lo := Vector3(x0, y0, z0)
	var hi := Vector3(x1, y1, z1)
	return [Transform3D(Basis.IDENTITY, (lo + hi) * 0.5), hi - lo]
