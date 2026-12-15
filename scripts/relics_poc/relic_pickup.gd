extends Node3D
## World pickup for one totem (relics_poc proof of concept). A hex projector pad throws up the totem's holo-icon (cut from
## the concept sheet) inside two counter-rotating gyro rings. Walking into it calls RelicsPoc.add_relic(), which places the
## totem straight into the next open Totems Slot (never into the storage grid). If the bar refuses it (full, already
## installed, totems switched off) the pickup stays and says why.

const RelicDefs := preload("res://scripts/relics_poc/relic_defs.gd")
const RelicFx := preload("res://scripts/relics_poc/relic_fx.gd")

var relic_id: String = "lasso"
var manager: Node
var player: Node3D
var pickup_radius: float = 1.25
var hover_height: float = 1.2
var icon_size: float = 0.78

var _icon: MeshInstance3D
var _rings: Array[MeshInstance3D] = []
var _t: float = 0.0
var _refuse_until: int = 0
var _taken: bool = false
var _tag: Label3D
var _col: Color

func _ready() -> void:
	var def := RelicDefs.get_def(relic_id)
	_col = RelicDefs.color_of(relic_id)
	_t = randf() * 6.0
	var steel := RelicFx.metal_mat(Color(0.1, 0.12, 0.16), 0.38, 0.85)
	# projector pad: hex plate, bevel ring, glowing lens
	RelicFx._mi(self, RelicFx._cyl(0.46, 0.07, 0.4, 6), steel, Vector3(0.0, 0.035, 0.0))
	RelicFx._mi(self, RelicFx._cyl(0.3, 0.05, 0.26, 6), RelicFx.metal_mat(Color(0.16, 0.19, 0.24), 0.3, 0.9), Vector3(0.0, 0.095, 0.0))
	RelicFx._mi(self, RelicFx._cyl(0.2, 0.012, -1.0, 20), RelicFx.glow_mat(_col, 2.2), Vector3(0.0, 0.125, 0.0))
	RelicFx._mi(self, RelicFx._torus(0.43, 0.014), RelicFx.glow_mat(RelicDefs.CYAN, 2.0), Vector3(0.0, 0.075, 0.0))
	for i in 6: # magenta corner studs
		var a := TAU * float(i) / 6.0
		RelicFx._mi(self, RelicFx._cyl(0.022, 0.03, -1.0, 6), RelicFx.glow_mat(RelicDefs.MAGENTA, 1.8), Vector3(cos(a) * 0.36, 0.08, sin(a) * 0.36))
	# projection cone
	RelicFx._mi(self, RelicFx._cyl(0.2, hover_height - 0.2, 0.42, 20), RelicFx.glow_mat(_col, 1.0, 0.07, true), Vector3(0.0, 0.12 + (hover_height - 0.2) * 0.5, 0.0))
	# holo-icon
	_icon = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(icon_size, icon_size)
	_icon.mesh = qm
	var im := StandardMaterial3D.new()
	im.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	im.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	im.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	im.albedo_texture = RelicDefs.icon(relic_id)
	im.albedo_color = Color(1.25, 1.25, 1.25, 1.0)
	im.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_icon.material_override = im
	_icon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_icon.position.y = hover_height
	add_child(_icon)
	for i in 2:
		var ring := RelicFx._mi(self, RelicFx._torus(icon_size * 0.72, 0.011), RelicFx.glow_mat(RelicDefs.CYAN if i == 0 else RelicDefs.MAGENTA, 2.2), Vector3(0.0, hover_height, 0.0))
		_rings.append(ring)
	var tag := Label3D.new()
	tag.text = "%02d. %s" % [int(def.get("num", 0)), str(def.get("name", relic_id))]
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 44
	tag.pixel_size = 0.0034
	tag.outline_size = 10
	tag.modulate = Color(0.92, 0.97, 1.0)
	tag.outline_modulate = Color(0.02, 0.05, 0.08)
	if RelicFx.font() != null:
		tag.font = RelicFx.font()
	tag.position.y = hover_height + icon_size * 0.5 + 0.34
	add_child(tag)
	_tag = tag
	var l := OmniLight3D.new()
	l.light_color = _col
	l.light_energy = 1.1
	l.omni_range = 3.2
	l.position.y = hover_height
	add_child(l)

func _process(delta: float) -> void:
	if _taken:
		return
	_t += delta
	_icon.position.y = hover_height + sin(_t * 2.0) * 0.06
	for i in _rings.size():
		var r := _rings[i]
		r.position.y = _icon.position.y
		r.rotation = Vector3(_t * (0.9 if i == 0 else -0.7) + i * 1.3, _t * 0.6, PI * 0.5 * i + _t * 0.3)
	if player == null or not is_instance_valid(player) or manager == null or not is_instance_valid(manager):
		return
	var d := player.global_position - global_position
	if Vector2(d.x, d.z).length() > pickup_radius or absf(d.y) > 2.0:
		return
	if bool(manager.call("add_relic", relic_id)):
		_collect()
	elif Time.get_ticks_msec() >= _refuse_until:
		_refuse_until = Time.get_ticks_msec() + 1600
		RelicFx.float_text(get_parent(), global_position + Vector3(0.0, hover_height + 0.9, 0.0), str(manager.call("refusal_reason", relic_id)), RelicDefs.MAGENTA, 26)

## Smaller, wrapped caption for pads that stand close together (the boss racks): font size and wrap width in pixels.
func set_label_style(font_size: int, wrap_width_px: float) -> void:
	if _tag == null:
		return
	_tag.font_size = font_size
	_tag.outline_size = 8
	_tag.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tag.width = wrap_width_px
	_tag.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_tag.position.y = hover_height + icon_size * 0.5 + 0.2

func _collect() -> void:
	_taken = true
	var pos := global_position + Vector3(0.0, hover_height, 0.0)
	RelicFx.burst(get_parent(), pos, _col, 30, 5.0, -2.0, 0.6, 0.1)
	RelicFx.shock_ring(get_parent(), global_position + Vector3(0.0, 0.14, 0.0), 1.6, _col, 0.45, 12.0)
	RelicFx.flash_light(get_parent(), pos, _col, 4.0, 5.0, 0.4)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3(1.0, 0.02, 1.0), 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)
