extends Control
const Ascension := preload("res://scripts/ascension.gd")
## HP Stim-Pack HUD + the heal key. Built by health_hud.gd (one per level, on the same CanvasLayer as the Health /
## OVER CHARGE bars), so it needs no scene edits.
##   "STIMS: X/6" plate with the injector icon, one pip per carried stim and the key badge, in the bottom-right corner
##   of the screen (plate_offset, set from health_hud.gd's stim_hud_offset export).
##   Pressing the heal key (StimPacks.stim_heal_key, V) during play injects one stim: injector sound, green screen-edge
##   pulse, a sweep over the regained part of the Health Bar and a "+35 HP" readout.
##   With no stims left, or HP already full, nothing is spent: the plate blinks and says why.
## Counts and tunables live in stim_packs.gd (exported on health_hud.gd, "HP Stim-Pack" group).

const StimPacks := preload("res://scripts/stim_packs.gd")
const PlayerHealth := preload("res://scripts/player_health.gd")
const CharacterRoster := preload("res://scripts/character_roster.gd")
const StimPackUseAnimation := preload("res://scripts/stim_pack_use_animation.gd")

## Stim accent colours, taken from StimPacks.stim_color (health_hud.gd export stim_color). The names are historical.
var STIM_GREEN: Color = StimPacks.stim_color
var STIM_PALE: Color = StimPacks.stim_color_pale()
const STIM_DARK := Color(0.02, 0.07, 0.05)
const WARN_RED := Color(1.0, 0.3, 0.3)
const PLATE_SIZE := Vector2(198.0, 70.0)
const ICON_SIZE := 58.0
const MAX_PIPS_DRAWN := 10

## Offset (pixels, 1280x720 canvas) of the plate's bottom-right corner from the screen's bottom-right corner.
## Negative = inward (left / up). Set before add_child; health_hud.gd passes its stim_hud_offset export.
var plate_offset: Vector2 = Vector2(-28.0, -24.0)

## Play the injection animation on the character and heal gradually after it (stim_pack_use_animation.gd holds the
## timing: 1.0 s animation, then stim_heal_duration 0.5 s of healing). Off = the old instant heal.
var use_animation_enabled: bool = true

var _use_anim: Node
var _use_anim_root: Node3D
var _use_before_fraction: float = 0.0
var _player: Node
var _font: Font
var _bar_fill: ColorRect
var _bar_w: float = 360.0
var _plate: Control
var _icon: TextureRect
var _count_label: Label
var _key_label: Label
var _float_label: Label
var _flash: ColorRect
var _flash_mat: ShaderMaterial
var _bar_sweep: ColorRect
var _bar_glow: ColorRect
var _last_count: int = -1
var _last_max: int = -1
var _last_gained: int = 0
var _last_key: String = ""
var _plate_tween: Tween
var _float_tween: Tween
var _flash_tween: Tween
var _sweep_tween: Tween
var _warn_until_msec: int = 0
var _plate_home: Vector2
static var _inject_sfx: AudioStreamWAV
static var _denied_sfx: AudioStreamWAV

## Call before add_child. bar_fill is the Health Bar's fill rect (the heal sweep is drawn over it).
func setup(player: Node, font: Font, bar_fill: ColorRect, bar_w: float) -> void:
	_player = player
	_font = font
	_bar_fill = bar_fill
	_bar_w = bar_w

func _ready() -> void:
	name = "StimPackHud"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	_last_gained = StimPacks.gained_serial
	_refresh(true)

func _build() -> void:
	# Green screen-edge pulse on a heal (the mirror of health_hud's red low-health vignette).
	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform float intensity = 0.0;
uniform vec4 tint : source_color = vec4(1.0, 0.1, 0.12, 1.0);
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float d = length(p * vec2(0.9, 1.0));
	float edge = smoothstep(0.45, 1.3, d);
	COLOR = vec4(tint.rgb, clamp(edge * intensity, 0.0, 0.8));
}
"""
	_flash_mat = ShaderMaterial.new()
	_flash_mat.shader = sh
	_flash_mat.set_shader_parameter("tint", STIM_GREEN)
	_flash.material = _flash_mat
	add_child(_flash)

	# Heal sweep + glow over the Health Bar.
	if _bar_fill != null and is_instance_valid(_bar_fill) and _bar_fill.get_parent() != null:
		_bar_glow = ColorRect.new()
		_bar_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bar_glow.position = _bar_fill.position
		_bar_glow.size = _bar_fill.size
		_bar_glow.color = Color(STIM_PALE.r, STIM_PALE.g, STIM_PALE.b, 0.0)
		_bar_fill.get_parent().add_child(_bar_glow)
		_bar_sweep = ColorRect.new()
		_bar_sweep.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bar_sweep.position = _bar_fill.position
		_bar_sweep.size = Vector2(0.0, _bar_fill.size.y)
		_bar_sweep.color = Color(1.0, 1.0, 1.0, 0.0)
		_bar_fill.get_parent().add_child(_bar_sweep)

	# Plate: bottom-right corner of the screen, its bottom level with the OVER CHARGE bar.
	_plate = Control.new()
	_plate.name = "StimPlate"
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_plate.offset_right = plate_offset.x
	_plate.offset_left = plate_offset.x - PLATE_SIZE.x
	_plate.offset_bottom = plate_offset.y
	_plate.offset_top = plate_offset.y - PLATE_SIZE.y
	_plate.pivot_offset = PLATE_SIZE * 0.5
	_plate.draw.connect(_draw_plate)
	add_child(_plate)
	_icon = TextureRect.new()
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon.texture = CharacterRoster.load_texture(StimPacks.ICON_PATH)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_icon.position = Vector2(6.0, 6.0)
	_icon.size = Vector2(ICON_SIZE, ICON_SIZE)
	_icon.pivot_offset = _icon.size * 0.5
	_plate.add_child(_icon)
	_count_label = _make_label(20, STIM_PALE, STIM_GREEN.darkened(0.85))
	_count_label.position = Vector2(70.0, 5.0)
	_count_label.size = Vector2(PLATE_SIZE.x - 76.0, 28.0)
	_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_plate.add_child(_count_label)
	_key_label = _make_label(13, STIM_PALE, STIM_GREEN.darkened(0.9))
	_key_label.add_theme_constant_override("outline_size", 3)
	_key_label.position = Vector2(4.0, PLATE_SIZE.y - 23.0)
	_key_label.size = Vector2(22.0, 19.0)
	_plate.add_child(_key_label)

	# "+35 HP" / "HP FULL" / "NO STIMS" readout, on the HP row above the bar's right end.
	_float_label = _make_label(20, STIM_GREEN, STIM_GREEN.darkened(0.86))
	_float_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_float_label.offset_left = 36.0 + _bar_w - 180.0
	_float_label.offset_right = 36.0 + _bar_w + 8.0
	_float_label.offset_top = -112.0
	_float_label.offset_bottom = -84.0
	_float_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_float_label.modulate.a = 0.0
	add_child(_float_label)
	_plate_home = Vector2(_plate.offset_left, _plate.offset_top)

func _make_label(font_px: int, col: Color, outline: Color) -> Label:
	var l := Label.new()
	if _font != null:
		l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", font_px)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", outline)
	l.add_theme_constant_override("outline_size", 5)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

# ---------------------------------------------------------------- drawing

func _draw_plate() -> void:
	var count := StimPacks.count()
	var cap := maxi(StimPacks.stim_pack_max, 1)
	var warn := Time.get_ticks_msec() < _warn_until_msec and int(Time.get_ticks_msec() / 70) % 2 == 0
	var edge := WARN_RED if warn else (STIM_GREEN if count > 0 else Color(0.5, 0.5, 0.52))
	# Frame + dark back, the same flat build as the Health / OVER CHARGE bars.
	_plate.draw_rect(Rect2(Vector2.ZERO, PLATE_SIZE), Color(edge.r, edge.g, edge.b, 0.9))
	_plate.draw_rect(Rect2(Vector2(2.0, 2.0), PLATE_SIZE - Vector2(4.0, 4.0)), Color(0.02, 0.05, 0.07, 0.94))
	# Icon well with corner ticks.
	var well := Rect2(4.0, 4.0, ICON_SIZE + 4.0, ICON_SIZE + 4.0)
	_plate.draw_rect(well, Color(STIM_GREEN.r * 0.16, STIM_GREEN.g * 0.16 + 0.03, STIM_GREEN.b * 0.16 + 0.04, 0.95))
	_plate.draw_rect(Rect2(well.end.x, 4.0, 2.0, well.size.y), Color(edge.r, edge.g, edge.b, 0.55))
	# Cooldown: the icon well drains from the top while the next dose charges.
	var cd := StimPacks.cooldown_fraction()
	if cd > 0.0:
		_plate.draw_rect(Rect2(well.position, Vector2(well.size.x, well.size.y * cd)), Color(0.0, 0.02, 0.01, 0.72))
		_plate.draw_rect(Rect2(well.position.x, well.position.y + well.size.y * cd - 1.0, well.size.x, 2.0), STIM_PALE)
	# Key badge on the icon's lower-left corner.
	var badge := Rect2(4.0, PLATE_SIZE.y - 24.0, 22.0, 20.0)
	_plate.draw_rect(badge, Color(edge.r, edge.g, edge.b, 0.95))
	_plate.draw_rect(badge.grow(-2.0), Color(STIM_GREEN.r * 0.09, STIM_GREEN.g * 0.09 + 0.02, STIM_GREEN.b * 0.09 + 0.02, 1.0))
	# One little vial per stim slot.
	var shown := mini(cap, MAX_PIPS_DRAWN)
	var area_w := PLATE_SIZE.x - 70.0 - 8.0
	var step := minf(area_w / float(shown), 20.0)
	var pw := maxf(step - 6.0, 4.0)
	for i in shown:
		var x := 70.0 + float(i) * step
		var y := 38.0
		var full := i < count
		var cap_col := Color(0.62, 0.66, 0.7) if full else Color(0.3, 0.34, 0.36)
		_plate.draw_rect(Rect2(x + pw * 0.25, y, pw * 0.5, 3.0), cap_col) # plunger stub
		_plate.draw_rect(Rect2(x, y + 3.0, pw, 4.0), cap_col) # cap
		var body := Rect2(x + 1.0, y + 7.0, pw - 2.0, 14.0)
		if full:
			_plate.draw_rect(body.grow(1.0), Color(STIM_GREEN.r, STIM_GREEN.g, STIM_GREEN.b, 0.35))
			_plate.draw_rect(body, STIM_GREEN)
			_plate.draw_rect(Rect2(body.position + Vector2(1.5, 1.5), Vector2(2.0, body.size.y - 3.0)), Color(1.0, 0.94, 0.94, 0.9)) # glass glint
		else:
			_plate.draw_rect(body, Color(0.1, 0.1, 0.11))
			_plate.draw_rect(body, Color(0.38, 0.34, 0.35, 0.9), false, 1.0)
		_plate.draw_rect(Rect2(x + pw * 0.5 - 1.0, y + 21.0, 2.0, 4.0), cap_col) # needle

func _refresh(force: bool = false) -> void:
	var count := StimPacks.count()
	var cap := StimPacks.stim_pack_max
	var key := StimPacks.stim_heal_key.strip_edges().to_upper()
	if not force and count == _last_count and cap == _last_max and key == _last_key:
		return
	_last_count = count
	_last_max = cap
	_last_key = key
	_count_label.text = "STIMS: %d/%d" % [count, cap]
	_count_label.add_theme_color_override("font_color", WARN_RED.lerp(STIM_PALE, 0.25) if count <= 0 else STIM_PALE)
	_key_label.text = key.left(3)
	_icon.modulate = Color(0.5, 0.55, 0.52, 0.75) if count <= 0 else Color.WHITE
	_plate.queue_redraw()

func _process(_delta: float) -> void:
	_refresh()
	if PlayerHealth.is_dead and _use_anim != null and is_instance_valid(_use_anim) and bool(_use_anim.call("is_busy")):
		_use_anim.call("cancel")
	if StimPacks.gained_serial != _last_gained:
		_last_gained = StimPacks.gained_serial
		_bump_plate(1.22)
	if StimPacks.cooldown_fraction() > 0.0 or Time.get_ticks_msec() < _warn_until_msec + 120:
		_plate.queue_redraw()

# ---------------------------------------------------------------- input

func _is_heal_key(event: InputEventKey) -> bool:
	var key_str := StimPacks.stim_heal_key.strip_edges().to_upper()
	if key_str == "":
		key_str = "V"
	var code := OS.find_keycode_from_string(key_str)
	if code == KEY_NONE:
		code = KEY_V
	return event.keycode == code or event.physical_keycode == code

## Only during play: not while paused, dead, sitting, in the inventory, or with controls locked (shop, cutscenes, banners).
func _gameplay_active() -> bool:
	if get_tree().paused or PlayerHealth.is_dead:
		return false
	if _player == null or not is_instance_valid(_player):
		return false
	if not bool(_player.get("controls_enabled")) or bool(_player.get("inventory_open")) or bool(_player.get("is_sitting")):
		return false
	return true

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if not _is_heal_key(event as InputEventKey) or not _gameplay_active():
		return
	inject()
	get_viewport().set_input_as_handled()

## Tries to inject one stim (same as pressing the heal key). Returns true if a stim was spent.
## With use_animation_enabled the character plays the injection first and the HP arrives gradually after it;
## the HUD heal effects (sound, edge pulse, bar sweep, "+35 HP") fire when the HP starts to arrive.
func inject() -> bool:
	var anim := _get_use_animation()
	if anim != null and bool(anim.call("is_busy")):
		return false
	var before := PlayerHealth.fraction()
	var res: Dictionary = StimPacks.try_begin_use() if anim != null else StimPacks.try_use()
	if bool(res.get("ok", false)):
		if anim != null:
			_use_before_fraction = before
			_refresh(true)
			_bump_plate(0.86)
			if Ascension.active(14): # ascension 14: the heal trickles in (rate per second, capped seconds) instead of 0.5 s
				anim.set("stim_heal_duration", minf(StimPacks.stim_heal_amount / maxf(Ascension.stim_heal_rate_per_second, 0.1), Ascension.stim_heal_max_seconds))
			elif anim.get("stim_heal_duration") != null and float(anim.get("stim_heal_duration")) > 0.5:
				anim.set("stim_heal_duration", 0.5)
			anim.call("use", StimPacks.stim_heal_amount)
			var tl: Dictionary = anim.call("get_timeline")
			StimPacks.set_using(float(tl.get("heal_end", 1.62)) + 0.5)
		else:
			_on_injected(before, float(res.get("healed", 0.0)))
		return true
	match str(res.get("reason", "")):
		StimPacks.REASON_EMPTY:
			_on_refused("NO STIMS", WARN_RED)
		StimPacks.REASON_FULL_HP:
			_on_refused("HP FULL", Color(0.6, 1.0, 1.0))
	return false

## The use animation bound to the player's current model, or null (disabled, no player, script missing): instant heal then.
func _get_use_animation() -> Node:
	if not use_animation_enabled or _player == null or not is_instance_valid(_player):
		return null
	var root := _player.get("visual") as Node3D
	if root == null:
		root = _player as Node3D
	if root == null:
		return null
	if _use_anim == null or not is_instance_valid(_use_anim):
		_use_anim = StimPackUseAnimation.new()
		_use_anim.name = "StimPackUseAnimation"
		_use_anim.set("heal_sink", Callable(self, "_on_use_heal"))
		_use_anim.set("stim_glow_color", StimPacks.stim_color)
		_use_anim.connect("heal_started", Callable(self, "_on_use_heal_started"))
		_use_anim.connect("use_finished", Callable(self, "_on_use_finished"))
		_player.add_child(_use_anim)
		_use_anim_root = null
	if _use_anim_root != root:
		_use_anim_root = root
		_use_anim.call("setup", root)
	return _use_anim

func _on_use_finished() -> void:
	StimPacks.set_using(0.0)

func _exit_tree() -> void:
	StimPacks.set_using(0.0)

func _on_use_heal(amount: float) -> void:
	PlayerHealth.heal(amount)

func _on_use_heal_started(total: float) -> void:
	var room := maxf(PlayerHealth.max_health - PlayerHealth.current_health(), 0.0)
	_on_injected(PlayerHealth.fraction(), minf(total, room))

func _on_injected(before_fraction: float, healed: float) -> void:
	_play(_make_inject_sfx(), -4.0)
	_refresh(true)
	_bump_plate(0.86)
	_show_float("+%d HP" % int(round(healed)), STIM_GREEN)
	# Screen-edge pulse.
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_mat.set_shader_parameter("intensity", 0.6)
	_flash_tween = create_tween()
	_flash_tween.tween_method(func(v: float) -> void: _flash_mat.set_shader_parameter("intensity", v), 0.6, 0.0, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# Health Bar: white-green sweep over the part that just came back, plus a soft glow along the whole fill.
	if _bar_sweep != null and is_instance_valid(_bar_sweep):
		var after := clampf(PlayerHealth.fraction() + healed / maxf(PlayerHealth.max_health, 0.001), 0.0, 1.0) if (_use_anim != null and is_instance_valid(_use_anim) and bool(_use_anim.call("is_busy"))) else PlayerHealth.fraction()
		if _sweep_tween != null and _sweep_tween.is_valid():
			_sweep_tween.kill()
		_bar_sweep.position.x = _bar_fill.position.x + _bar_w * before_fraction
		_bar_sweep.size.x = maxf(_bar_w * (after - before_fraction), 0.0)
		_bar_sweep.color = Color(STIM_PALE.r, STIM_PALE.g, STIM_PALE.b, 0.95)
		_bar_glow.size.x = _bar_w * after
		_bar_glow.color = Color(STIM_PALE.r, STIM_PALE.g, STIM_PALE.b, 0.5)
		_sweep_tween = create_tween().set_parallel(true)
		_sweep_tween.tween_property(_bar_sweep, "color:a", 0.0, 0.75).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_sweep_tween.tween_property(_bar_glow, "color:a", 0.0, 0.45)

func _on_refused(text: String, col: Color) -> void:
	_play(_make_denied_sfx(), -9.0)
	_show_float(text, col)
	_warn_until_msec = Time.get_ticks_msec() + 360
	if _plate_tween != null and _plate_tween.is_valid():
		_plate_tween.kill()
	_plate.scale = Vector2.ONE
	_plate_tween = create_tween()
	for dx in [5.0, -5.0, 3.0, -3.0, 0.0]:
		_plate_tween.tween_property(_plate, "offset_left", _plate_home.x + dx, 0.045)
		_plate_tween.parallel().tween_property(_plate, "offset_right", _plate_home.x + dx + PLATE_SIZE.x, 0.045)
	_plate.queue_redraw()

func _bump_plate(from_scale: float) -> void:
	if _plate_tween != null and _plate_tween.is_valid():
		_plate_tween.kill()
	_plate.offset_left = _plate_home.x
	_plate.offset_right = _plate_home.x + PLATE_SIZE.x
	_plate.scale = Vector2.ONE * from_scale
	_count_label.add_theme_color_override("font_color", Color.WHITE)
	_plate_tween = create_tween()
	_plate_tween.tween_property(_plate, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_plate_tween.tween_callback(func() -> void: _refresh(true))

func _show_float(text: String, col: Color) -> void:
	if _float_tween != null and _float_tween.is_valid():
		_float_tween.kill()
	_float_label.text = text
	_float_label.add_theme_color_override("font_color", col)
	_float_label.modulate.a = 1.0
	_float_label.offset_top = -112.0
	_float_label.offset_bottom = -84.0
	_float_tween = create_tween()
	_float_tween.tween_interval(0.35)
	_float_tween.tween_property(_float_label, "modulate:a", 0.0, 0.6)
	_float_tween.parallel().tween_property(_float_label, "offset_top", -120.0, 0.6)
	_float_tween.parallel().tween_property(_float_label, "offset_bottom", -92.0, 0.6)

# ---------------------------------------------------------------- sound (procedural, no asset needed)

func _play(stream: AudioStream, volume_db: float) -> void:
	var ap := AudioStreamPlayer.new()
	ap.stream = stream
	ap.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") != -1 else &"Master"
	ap.volume_db = volume_db
	add_child(ap)
	ap.finished.connect(ap.queue_free)
	ap.play()

## Injector: trigger click, short pneumatic hiss, then a clean two-note rise as the dose lands.
static func _make_inject_sfx() -> AudioStreamWAV:
	if _inject_sfx != null:
		return _inject_sfx
	var rate := 22050
	var n := int(rate * 0.62)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 960942
	var lp := 0.0
	for i in n:
		var t := float(i) / float(rate)
		var white := rng.randf_range(-1.0, 1.0)
		var s := 0.0
		# Click: a few milliseconds of bright noise and a 2.4 kHz tick.
		s += (white * 0.7 + sin(TAU * 2400.0 * t) * 0.6) * exp(-t * 240.0)
		# Hiss: low-passed noise that opens fast and bleeds off.
		lp += (white - lp) * 0.38
		var ht := t - 0.028
		if ht > 0.0:
			s += lp * 0.5 * minf(ht / 0.012, 1.0) * exp(-ht * 15.0)
		# Dose lands: E5 then B5, a touch of shimmer.
		var ct := t - 0.13
		if ct > 0.0:
			var f := 659.3 if ct < 0.1 else 987.8
			var nt := ct if ct < 0.1 else ct - 0.1
			var env := minf(nt / 0.006, 1.0) * exp(-nt * 7.5)
			s += (sin(TAU * f * t) * 0.34 + sin(TAU * f * 2.0 * t) * 0.09 + sin(TAU * f * 3.01 * t) * 0.04) * env
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 26000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	_inject_sfx = w
	return w

## Empty / not needed: two dull ticks.
static func _make_denied_sfx() -> AudioStreamWAV:
	if _denied_sfx != null:
		return _denied_sfx
	var rate := 22050
	var n := int(rate * 0.2)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / float(rate)
		var lt := t if t < 0.09 else t - 0.09
		var env := minf(lt / 0.003, 1.0) * exp(-lt * 55.0)
		var s := (sin(TAU * 170.0 * t) + 0.4 * signf(sin(TAU * 340.0 * t))) * 0.5 * env
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 22000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	_denied_sfx = w
	return w
