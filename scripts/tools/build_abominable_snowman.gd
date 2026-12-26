extends SceneTree
## Builds the Abominable Snowman files used by abominable_snowman_boss.gd (Broken Car boss):
##   godot --headless --path . --script res://scripts/tools/build_abominable_snowman.gd
## Writes to assets/enemies/abominable/:
##   yeti_body.res   the body of Mixamo's "Mutant", reshaped: the claw arm is replaced by a mirror of the good one, bulked up,
##                   with a fur map in the vertex colours (R = fur length, G = skin shade, B = random tuft) and two curved horns
##   yeti_clips.res  "slam_leap": the Mutant's leaping smash with the leap taken out (feet stay on the deck, fists go up and crash down).
##                   His other clips are added by build_abominable_moves.gd (run that one after this).
## Skeleton and skin stay those of Mutant.fbx, so every clip in assets/enemies/mutant/mutant_clips.res plays on it.

const MixamoModel := preload("res://scripts/mixamo_model.gd")
const SRC := "res://animations/mixamo/mutant/Mutant.fbx"
const CLIPS := "res://assets/enemies/mutant/mutant_clips.res"
const OUT := "res://assets/enemies/abominable/"

var _skel: Skeleton3D
var _names: PackedStringArray = []       # skin bind -> short bone name
var _bind: Dictionary = {}               # short bone name -> skin bind
var _curl: Dictionary = {}               # right finger bind -> transform that bends it like the idle pose

func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var body := (load(SRC) as PackedScene).instantiate()
	_skel = MixamoModel.skeleton_of(body)
	var mi := body.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	for i in mi.skin.get_bind_count():
		var n := String(mi.skin.get_bind_name(i))
		if n == "":
			n = _skel.get_bone_name(mi.skin.get_bind_bone(i))
		n = n.trim_prefix("mixamorig_").trim_prefix("mixamorig:")
		_names.append(n)
		_bind[n] = i
	var lib := load(CLIPS) as AnimationLibrary
	_make_curl(lib.get_animation(&"breathe"))
	var err := ResourceSaver.save(_build_mesh(mi), OUT + "yeti_body.res", ResourceSaver.FLAG_COMPRESS)
	# Dec 15: yeti_clips.res now holds his whole moveset (build_abominable_moves.gd); only the grounded leap is refreshed here.
	var clips := AnimationLibrary.new()
	if ResourceLoader.exists(OUT + "yeti_clips.res"):
		clips = load(OUT + "yeti_clips.res") as AnimationLibrary
	if clips.has_animation(&"slam_leap"):
		clips.remove_animation(&"slam_leap")
	clips.add_animation(&"slam_leap", _grounded(lib.get_animation(&"leap")))
	err += ResourceSaver.save(clips, OUT + "yeti_clips.res", ResourceSaver.FLAG_COMPRESS)
	body.free()
	print("build finished, error code ", err)
	quit(err)

# ---------------------------------------------------------------- pose sampling

func _short(i: int) -> String:
	return _skel.get_bone_name(i).trim_prefix("mixamorig_").trim_prefix("mixamorig:")

## Global bone transforms of the whole skeleton at second `t` of `a`.
func _pose(a: Animation, t: float) -> Array[Transform3D]:
	var local: Array[Transform3D] = []
	for i in _skel.get_bone_count():
		local.append(_skel.get_bone_rest(i))
	for tr in a.get_track_count():
		var b := _skel.find_bone(a.track_get_path(tr).get_concatenated_subnames())
		if b < 0:
			continue
		if a.track_get_type(tr) == Animation.TYPE_ROTATION_3D:
			local[b].basis = Basis(a.rotation_track_interpolate(tr, t))
		elif a.track_get_type(tr) == Animation.TYPE_POSITION_3D:
			local[b].origin = a.position_track_interpolate(tr, t)
	var out: Array[Transform3D] = []
	for i in local.size():
		var p := _skel.get_bone_parent(i)
		out.append(local[i] if p < 0 else out[p] * local[i])
	return out

func _make_curl(idle: Animation) -> void:
	var g := _pose(idle, 0.0)
	var hand := MixamoModel.bone(_skel, "RightHand")
	var back := _skel.get_bone_global_rest(hand) * g[hand].affine_inverse()
	for i in _skel.get_bone_count():
		var n := _short(i)
		if n.begins_with("RightHand") and n != "RightHand" and _bind.has(n):
			_curl[_bind[n]] = back * g[i] * _skel.get_bone_global_rest(i).affine_inverse()

## Same movement with the hips lowered frame by frame until the lowest foot stands on the deck.
func _grounded(src: Animation) -> Animation:
	var a := src.duplicate(true) as Animation
	a.loop_mode = Animation.LOOP_NONE
	var feet: Array[int] = []
	for n in ["LeftToeBase", "RightToeBase", "LeftFoot", "RightFoot"]:
		feet.append(MixamoModel.bone(_skel, n))
	var knees: Array[int] = [MixamoModel.bone(_skel, "LeftLeg"), MixamoModel.bone(_skel, "RightLeg")]
	var hips := MixamoModel.bone(_skel, "Hips")
	var track := -1
	for i in a.get_track_count():
		if a.track_get_type(i) == Animation.TYPE_POSITION_3D and a.track_get_path(i).get_concatenated_subnames() == _skel.get_bone_name(hips):
			track = i
	var keys: Array[Vector3] = []
	var n := int(ceil(a.length * 30.0))
	for k in n + 1:
		var t := minf(k / 30.0, a.length)
		var g := _pose(src, t)
		var low := INF
		for f in feet:
			low = minf(low, g[f].origin.y - _skel.get_bone_global_rest(f).origin.y)
		for f in knees:
			low = minf(low, g[f].origin.y - 0.1)
		keys.append(src.position_track_interpolate(track, t) - Vector3(0.0, low, 0.0))
	for k in range(a.track_get_key_count(track) - 1, -1, -1):
		a.track_remove_key(track, k)
	for k in n + 1:
		a.position_track_insert_key(track, minf(k / 30.0, a.length), keys[k])
	return a

# ---------------------------------------------------------------- mesh

func _mix(a: Dictionary, b: Dictionary, u: float) -> Dictionary:
	var w := {}
	for k in a.w:
		w[k] = float(a.w[k]) * (1.0 - u)
	for k in b.w:
		w[k] = float(w.get(k, 0.0)) + float(b.w[k]) * u
	return {"p": (a.p as Vector3).lerp(b.p, u), "uv": (a.uv as Vector2).lerp(b.uv, u), "w": w}

func _build_mesh(mi: MeshInstance3D) -> ArrayMesh:
	var arr := mi.mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var all: Array[Dictionary] = []
	for i in vs.size():
		var w := {}
		for k in 4:
			if weights[i * 4 + k] > 0.0:
				w[bones[i * 4 + k]] = float(w.get(bones[i * 4 + k], 0.0)) + weights[i * 4 + k]
		all.append({"p": vs[i], "uv": uvs[i], "w": w})
	# Right half only, cut cleanly at the middle.
	var tris: Array = []
	for i in range(0, idx.size(), 3):
		var leg := 0.0 # the thighs overlap in the middle, so legs go by whose bone they follow, not by the cut
		for k in 3:
			leg += _leg_side(all[idx[i + k]])
		if leg > 0.6:
			tris.append([all[idx[i]], all[idx[i + 1]], all[idx[i + 2]]])
			continue
		elif leg < -0.6:
			continue
		var poly: Array = []
		for k in 3:
			var a := all[idx[i + k]]
			var b := all[idx[i + (k + 1) % 3]]
			var ax: float = a.p.x
			var bx: float = b.p.x
			if ax <= 0.0:
				poly.append(a)
			if (ax <= 0.0) != (bx <= 0.0):
				var c := _mix(a, b, ax / (ax - bx))
				c.p.x = 0.0
				poly.append(c)
		for k in range(1, poly.size() - 1):
			tris.append([poly[0], poly[k], poly[k + 1]])
	var half := tris.size()
	for i in half:
		var t: Array = tris[i]
		tris.append([_mirror(t[0]), _mirror(t[2]), _mirror(t[1])])
	var mesh := ArrayMesh.new()
	_commit(mesh, _finish(tris, true), "body")
	_commit(mesh, _finish(_horns(), false), "horns")
	return mesh

## +1 = moves with the right leg, -1 = with the left, 0 = anything else.
func _leg_side(v: Dictionary) -> float:
	var out := 0.0
	for b: int in v.w:
		if _names[b] in ["RightUpLeg", "RightLeg", "RightFoot", "RightToeBase"]:
			out += float(v.w[b])
		elif _names[b] in ["LeftUpLeg", "LeftLeg", "LeftFoot", "LeftToeBase"]:
			out -= float(v.w[b])
	return out

func _mirror(v: Dictionary) -> Dictionary:
	var p := Vector3.ZERO
	var w := {}
	var total := 0.0
	for b: int in v.w:
		var bw := float(v.w[b])
		total += bw
		p += bw * ((_curl[b] as Transform3D) * (v.p as Vector3) if _curl.has(b) else (v.p as Vector3))
		var n := _names[b]
		if n.begins_with("Right"):
			n = "Left" + n.trim_prefix("Right")
			if not _bind.has(n):
				n = "LeftHand"
		w[_bind[n]] = float(w.get(_bind[n], 0.0)) + bw
	p /= maxf(total, 0.0001)
	return {"p": Vector3(-p.x, p.y, p.z), "uv": v.uv, "w": w, "side": true}

## Smooth normals shared by every corner at one spot, then the yeti's shape and fur map.
func _finish(tris: Array, fur: bool) -> Dictionary:
	var nrm := {}
	for t: Array in tris:
		var n := ((t[2].p as Vector3) - (t[0].p as Vector3)).cross((t[1].p as Vector3) - (t[0].p as Vector3))
		for v: Dictionary in t:
			var key := Vector3i(((v.p as Vector3) * 5000.0).round())
			nrm[key] = (nrm.get(key, Vector3.ZERO) as Vector3) + n
	var out := {"p": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(), "b": PackedInt32Array(),
		"w": PackedFloat32Array(), "c": PackedColorArray(), "r": PackedFloat32Array(), "i": PackedInt32Array()}
	var seen := {}
	for t: Array in tris:
		for v: Dictionary in t:
			var p: Vector3 = v.p
			var key := Vector3i((p * 5000.0).round())
			var full := [key, Vector2i(((v.uv as Vector2) * 8192.0).round()), p.x > 0.0 or (v.has("side") and absf(p.x) < 0.02)]
			if seen.has(full):
				out.i.append(seen[full])
				continue
			var n := (nrm[key] as Vector3).normalized()
			if n.length_squared() < 0.5:
				n = Vector3.UP
			var m := _fur_map(p, n) if fur else Vector3(0.0, 0.5, 0.0)
			out.p.append(p + n * m.z)
			out.n.append(n)
			out.uv.append(v.uv)
			out.c.append(Color(m.x, m.y, randf(), 1.0))
			out.r.append_array(PackedFloat32Array([p.x, p.y, p.z]))
			var ks: Array = (v.w as Dictionary).keys()
			ks.sort_custom(func(a: int, b: int) -> bool: return float(v.w[a]) > float(v.w[b]))
			var sum := 0.0
			for k in mini(4, ks.size()):
				sum += float(v.w[ks[k]])
			for k in 4:
				out.b.append(ks[k] if k < ks.size() else 0)
				out.w.append(float(v.w[ks[k]]) / sum if k < ks.size() else 0.0)
			seen[full] = out.p.size() - 1
			out.i.append(out.p.size() - 1)
	return out

## x = fur length (0 bare .. 1 longest), y = skin shade, z = metres the body is padded out. Positions are the T-pose, 1.85 m tall.
func _fur_map(p: Vector3, n: Vector3) -> Vector3:
	var ax := absf(p.x)
	var length := 0.62
	var pad := 0.03
	if ax > 0.3: # arms
		length = lerpf(0.62, 0.95, smoothstep(0.45, 0.7, ax))
		pad = 0.035
		length *= 1.0 - smoothstep(0.84, 0.97, ax) # hands
		pad *= 1.0 - smoothstep(0.8, 0.9, ax)
	elif p.y > 1.5 and p.z > 0.02: # head
		var face := smoothstep(0.1, 0.2, p.z) * smoothstep(1.54, 1.6, p.y) * (1.0 - smoothstep(1.71, 1.77, p.y)) * (1.0 - smoothstep(0.09, 0.14, ax))
		length = 0.75 * (1.0 - face)
		pad = 0.012 * (1.0 - face)
	elif p.y > 1.15: # shoulders, mane, chest
		length = 0.8 + 0.2 * smoothstep(0.0, -0.15, p.z)
		pad = 0.045
	elif p.y < 0.85: # legs
		length = lerpf(0.95, 0.6, smoothstep(0.1, 0.6, p.y))
		pad = 0.05
		var foot := smoothstep(0.16, 0.06, p.y) * smoothstep(0.05, 0.16, p.z)
		length *= 1.0 - foot
		pad *= 1.0 - smoothstep(0.22, 0.1, p.y)
	if n.y < -0.5:
		length *= 0.8
	return Vector3(length, 0.5, pad)

## Two ridged horns sweeping out, back and up from the temples, riding on the head bone.
func _horns() -> Array:
	var out: Array = []
	var w := {_bind["Head"]: 1.0}
	for side: float in [-1.0, 1.0]:
		var rings: Array = []
		for k in 15:
			var u := k / 14.0
			var a := u * 2.3
			var c := Vector3(side * (0.075 + 0.17 * sin(a * 0.9)), 1.765 + 0.15 * (1.0 - cos(a)) * 0.9 + 0.02 * u, 0.10 - 0.10 * sin(u * PI) + 0.05 * u)
			var r := lerpf(0.04, 0.002, pow(u, 1.25)) * (1.0 + (0.12 if k % 2 == 0 else -0.04))
			rings.append([c, r])
		for k in 14:
			var dir := ((rings[k + 1][0] as Vector3) - (rings[k][0] as Vector3)).normalized()
			var e1 := dir.cross(Vector3(0.0, 0.0, 1.0)).normalized()
			var e2 := dir.cross(e1)
			for s in 10:
				var q: Array = []
				for cc: Array in [[k, s], [k, s + 1], [k + 1, s + 1], [k + 1, s]]:
					var ang: float = TAU * (int(cc[1]) % 10) / 10.0
					q.append({"p": (rings[cc[0]][0] as Vector3) + (e1 * cos(ang) + e2 * sin(ang)) * float(rings[cc[0]][1]), "uv": Vector2(cc[1] / 10.0, cc[0] / 14.0), "w": w})
				out.append([q[0], q[1], q[2]])
				out.append([q[0], q[2], q[3]])
	return out

func _commit(mesh: ArrayMesh, d: Dictionary, surf: String) -> void:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = d.p
	a[Mesh.ARRAY_NORMAL] = d.n
	a[Mesh.ARRAY_TEX_UV] = d.uv
	a[Mesh.ARRAY_COLOR] = d.c
	a[Mesh.ARRAY_CUSTOM0] = d.r
	a[Mesh.ARRAY_BONES] = d.b
	a[Mesh.ARRAY_WEIGHTS] = d.w
	a[Mesh.ARRAY_INDEX] = d.i
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	mesh.surface_set_name(mesh.get_surface_count() - 1, surf)
	print(surf, ": ", (d.p as PackedVector3Array).size(), " vertices, ", (d.i as PackedInt32Array).size() / 3, " triangles")
