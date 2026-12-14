extends RefCounted
## Shared "techno" wall / floor / ceiling surface textures for the Trial car (level_plane_1) and the
## Ocean car (ocean_car_1). Static helpers only: each car calls apply_trial() / apply_ocean() once from
## its _ready, passing its exported Techno Surfaces values. Surfaces fall back to the cars' original
## procedural materials if a texture file is missing.

const WALL_PATHS := ["res://assets/Environment/techno wall.jpg", "res://assets/Environment/techno wall.png"]
# The delivered floor image is named "techno fall.jpg" (typo for "floor"); both spellings are accepted.
const FLOOR_PATHS := [
	"res://assets/Environment/techno floor.jpg", "res://assets/Environment/techno floor.png",
	"res://assets/Environment/techno fall.jpg",
]
const CEILING_PATHS := ["res://assets/Environment/techno ceiling.jpg", "res://assets/Environment/techno ceiling.png"]

## Dim cool emission tint (the scenes have glow/bloom on: a white emission washes everything out).
const EMISSION_TINT := Color(0.16, 0.2, 0.26)

const CORRIDOR_HALF_WIDTH := 13.0 # doubled tutorial car (was 6.5)
const Z_MIN := -73.0 # doubled tutorial car (was -27.7)
const Z_MAX := 17.6

static func load_tex(paths: Array) -> Texture2D:
	for p in paths:
		if ResourceLoader.exists(p):
			var t := load(p) as Texture2D
			if t != null:
				return t
	return null

static func _triplanar_mat(tex: Texture2D, tile: float, tint: Color, rough: float, neon: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.albedo_color = tint
	m.roughness = rough
	m.metallic = 0.0
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * tile
	m.texture_repeat = true
	m.emission_enabled = true
	m.emission = EMISSION_TINT
	m.emission_texture = tex
	m.emission_energy_multiplier = neon
	return m

## Textured deck shader. mode 0 = plain, 1 = trial car (cyan centre guide strip), 2 = ocean (caustics).
static func _floor_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
uniform sampler2D floor_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float tile = 0.2;
uniform vec3 tint = vec3(0.6, 0.65, 0.7);
uniform vec3 emis_tint = vec3(0.16, 0.2, 0.26);
uniform float neon = 1.0;
uniform int mode = 0;
varying vec3 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 tex = texture(floor_tex, wpos.xz * tile).rgb;
	vec3 em = emis_tint * tex * neon;
	if (mode == 1) {
		float lane = (1.0 - smoothstep(0.05, 0.11, abs(wpos.x))) * step(-24.2, wpos.z) * step(wpos.z, 13.0);
		float dash = step(0.35, fract(wpos.z * 0.35));
		em += vec3(0.14, 0.85, 1.0) * lane * dash * 0.45;
	} else if (mode == 2) {
		vec2 p = wpos.xz * 0.9;
		float t = TIME * 0.5;
		float a = sin(p.x * 2.1 + t + sin(p.y * 1.7 - t));
		float b = sin(p.y * 2.3 - t * 1.2 + sin(p.x * 1.9 + t));
		float c = 1.0 - abs(a + b) * 0.5;
		float caustic = pow(clamp(c, 0.0, 1.0), 8.0);
		em += vec3(0.25, 0.85, 1.0) * caustic * 0.9;
	}
	ALBEDO = tex * tint;
	ROUGHNESS = 0.8;
	METALLIC = 0.0;
	EMISSION = em;
}
"""
	return sh

static func _floor_mat(tex: Texture2D, tile: float, tint: Color, neon: float, mode: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _floor_shader()
	m.set_shader_parameter("floor_tex", tex)
	m.set_shader_parameter("tile", tile)
	m.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	m.set_shader_parameter("emis_tint", Vector3(EMISSION_TINT.r, EMISSION_TINT.g, EMISSION_TINT.b))
	m.set_shader_parameter("neon", neon)
	m.set_shader_parameter("mode", mode)
	return m

static func _mesh_instances(node: Node, out: Array) -> void:
	if node is MeshInstance3D:
		out.append(node)
	for c in node.get_children():
		_mesh_instances(c, out)

## Single-sided overhead panel facing down (invisible from above, so a camera that rises over it is not blocked).
static func _add_ceiling_panel(parent: Node, mat: Material, y: float, size: Vector2, zc: float) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "TechnoCeiling"
	var pm := PlaneMesh.new()
	pm.size = size
	pm.material = mat
	mi.mesh = pm
	mi.rotation.x = PI # normal points down
	mi.position = Vector3(0.0, y, zc)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

# ---------------------------------------------------------------- Trial car (level_plane_1)

static func apply_trial(level: Node3D, wall_tile: float, floor_tile: float, ceiling_tile: float, neon: float) -> void:
	var wall_tex := load_tex(WALL_PATHS)
	var floor_tex := load_tex(FLOOR_PATHS)
	var ceil_tex := load_tex(CEILING_PATHS)
	if wall_tex != null:
		var walls := level.find_child("TrialCarWalls", true, false) # built under TutorialManager
		if walls != null:
			var wm := _triplanar_mat(wall_tex, wall_tile, Color(0.5, 0.55, 0.62), 0.7, neon)
			var meshes: Array = []
			_mesh_instances(walls, meshes)
			for mi in meshes:
				var m := mi as MeshInstance3D
				# Only the solid wall panels (their parent is a StaticBody); neon strips stay unshaded.
				if m.get_parent() is StaticBody3D:
					m.material_override = wm
	if floor_tex != null:
		var gmi := level.get_node_or_null("Ground/MeshInstance3D") as MeshInstance3D
		if gmi != null:
			gmi.material_override = _floor_mat(floor_tex, floor_tile, Color(0.6, 0.65, 0.72), neon, 1)
	if ceil_tex != null:
		var cm := _triplanar_mat(ceil_tex, ceiling_tile, Color(0.36, 0.4, 0.46), 0.7, neon)
		_add_ceiling_panel(level, cm, 7.0, Vector2(CORRIDOR_HALF_WIDTH * 2.0 + 6.0, Z_MAX - Z_MIN + 6.0), (Z_MAX + Z_MIN) * 0.5)

# ---------------------------------------------------------------- Ocean car (ocean_car_1)

static func apply_ocean(car: Node3D, wall_tile: float, floor_tile: float, ceiling_tile: float, neon: float) -> void:
	var world := car.get_node_or_null("OceanCarWorld")
	if world == null:
		return
	var wall_tex := load_tex(WALL_PATHS)
	var floor_tex := load_tex(FLOOR_PATHS)
	var ceil_tex := load_tex(CEILING_PATHS)
	var wm: StandardMaterial3D = null
	var cm: StandardMaterial3D = null
	if wall_tex != null:
		# Teal tint keeps the flooded-car mood.
		wm = _triplanar_mat(wall_tex, wall_tile, Color(0.36, 0.54, 0.62), 0.6, neon)
	if ceil_tex != null:
		cm = _triplanar_mat(ceil_tex, ceiling_tile, Color(0.36, 0.54, 0.62), 0.6, neon)
	if wm != null or cm != null:
		# The shell boxes (side/end walls and the sealed ceiling) are the solid BoxMesh bodies at least
		# 5 m tall or a thin slab; rocks (small boxes), pillars (cylinders) and ribs (not solid) are skipped.
		for child in world.get_children():
			if not (child is StaticBody3D):
				continue
			for g in child.get_children():
				var mi := g as MeshInstance3D
				if mi == null or not (mi.mesh is BoxMesh):
					continue
				var sz: Vector3 = (mi.mesh as BoxMesh).size
				if sz.y >= 5.0 and wm != null:
					mi.material_override = wm
				elif sz.y < 1.0 and maxf(sz.x, sz.z) > 10.0 and cm != null:
					mi.material_override = cm
	if floor_tex != null:
		var gmi: MeshInstance3D = null
		var ground := world.get_node_or_null("Ground")
		if ground != null:
			for g in ground.get_children():
				if g is MeshInstance3D:
					gmi = g
		if gmi != null:
			gmi.material_override = _floor_mat(floor_tex, floor_tile, Color(0.36, 0.54, 0.62), neon, 2)
