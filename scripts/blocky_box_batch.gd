extends RefCounted
## Blocky Car (blocky_car_1) helper: merges many small boxes into one ArrayMesh with per-box vertex colours, so a code-built
## figure (a mob, a pen animal, a lantern chain) draws in one call per moving part instead of one per box.
## Use: var b := BoxBatch.new(); b.add(size, transform, colour) ...; mesh_instance.mesh = b.commit(material).
## The material should set vertex_color_use_as_albedo (and vertex_color_is_srgb, since the colours are written like albedo colours).

var _st := SurfaceTool.new()
var _count: int = 0

const _FACES := [
	[Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
	[Vector3(-1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)],
	[Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)],
	[Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1)],
	[Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, 1, 0)],
	[Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 1, 0)],
]

func _init() -> void:
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)

func is_empty() -> bool:
	return _count == 0

## A box of `size` centred at the origin of `xf` (position, rotation), coloured `col`. `shade` darkens the underside.
func add(size: Vector3, xf: Transform3D, col: Color, shade: bool = false) -> void:
	var hs := size * 0.5
	for f in _FACES:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var c := n * hs
		var eu := (u * hs).abs()
		var ev := (v * hs).abs()
		var hu := eu.x + eu.y + eu.z
		var hv := ev.x + ev.y + ev.z
		var p := [c - u * hu - v * hv, c + u * hu - v * hv, c + u * hu + v * hv, c - u * hu + v * hv]
		var wn := (xf.basis * n).normalized()
		var fc := col
		if shade and n.y < -0.5:
			fc = Color(col.r * 0.6, col.g * 0.6, col.b * 0.6, col.a)
		var w: Array[Vector3] = []
		for k in 4:
			w.append(xf * (p[k] as Vector3))
		# Godot draws clockwise triangles as front faces: flip when the winding faces inward.
		var tri := [0, 1, 2, 0, 2, 3]
		if (w[1] - w[0]).cross(w[2] - w[0]).dot(wn) > 0.0:
			tri = [0, 2, 1, 0, 3, 2]
		for i in tri:
			_st.set_color(fc)
			_st.set_normal(wn)
			_st.set_uv(Vector2(float(i == 1 or i == 2), float(i >= 2)))
			_st.add_vertex(w[i])
	_count += 1

func commit(mat: Material) -> ArrayMesh:
	_st.set_material(mat)
	var m := _st.commit()
	return m
