extends SceneTree
## Renders the inventory / pickup icons of the 46 archetype weapons (weapon_drops.gd items use them):
## res://assets/weapons/archetype_icons/<id>.png, 256x256, transparent, weapon on the diagonal like the sheet boards.
## Needs a renderer (not --headless):  godot --path . --script res://scripts/tools/render_weapon_icons.gd

const Manager := preload("res://scripts/weapon_archetypes_manager.gd")
const Kit := preload("res://scripts/weapon_archetype_models.gd")
const OUT := "res://assets/weapons/archetype_icons/"
const SIZE := 256

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(SIZE, SIZE)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_4X
	root.add_child(vp)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.62, 0.75)
	e.ambient_light_energy = 0.9
	e.glow_enabled = true
	e.glow_intensity = 0.6
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	vp.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35, 30, 0)
	key.light_energy = 1.6
	vp.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, 200, 0)
	rim.light_energy = 1.1
	rim.light_color = Color(0.6, 0.8, 1.0)
	vp.add_child(rim)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.position = Vector3(0, 0, 5)
	vp.add_child(cam)
	cam.current = true
	var mgr: Node = Manager.new()
	root.add_child(mgr)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for id in mgr.call("all_ids"):
		var holder := Node3D.new()
		vp.add_child(holder)
		var m: Node3D = mgr.call("build_model", id, -1, "")
		holder.add_child(m)
		var bb := Kit.bounds(m)
		m.position = -bb.get_center()
		var gun := bb.size.x > bb.size.y * 1.3
		if gun:
			holder.rotation.y = PI
		elif maxf(bb.size.x, bb.size.y) > 0.45:
			holder.rotation.z = -PI * 0.25
		holder.rotation.x = 0.12
		var longest := maxf(bb.size.x, bb.size.y)
		cam.size = longest * (1.18 if gun else 1.12)
		for _f in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		img.save_png(ProjectSettings.globalize_path(OUT + id + ".png"))
		print("icon ", id)
		holder.queue_free()
		await process_frame
	quit(0)
