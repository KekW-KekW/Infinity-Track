extends CanvasLayer
## Doom Car first-person HUD (doom_car_1): the pump shotgun view sprite with its muzzle-flash burst, and an original retro
## status bar along the bottom of the screen: SHELLS (number + one pip per shell), the green-gem slot, an animated Space Nomad
## helmet face in the middle and HEALTH in percent. Text uses the project font (fonts/frosty_ui.tres). All art comes from
## doom_sprites.gd. The normal HUD (HP / OVER CHARGE bars, DATA CHIPS, STIMS) stays: the car lifts its bottom row above this bar.
## The car drives it: set_shells(), set_gem(), fire(), show_ouch(), show_happy(); health is read from PlayerHealth.

const Sprites := preload("res://scripts/doom_sprites.gd")
const PlayerHealth := preload("res://scripts/player_health.gd")
const FONT_PATH := "res://fonts/frosty_ui.tres"

## ---- set by the car before add_child
## Height of the status bar in canvas pixels (the canvas is 1280 x 720).
var bar_height: float = 104.0
## Screen pixels per art pixel for the shotgun and its flash.
var weapon_scale: float = 3.0
var flash_scale: float = 1.0
var magazine_size: int = 8
## How far the weapon sways while walking (canvas pixels).
var weapon_bob: float = 10.0
## Seconds the muzzle flash stays on screen.
var flash_time: float = 0.09
## Seconds of the pump stroke after a shot.
var pump_time: float = 0.3
var pump_delay: float = 0.22
var player: Node3D

var _font: Font
var _gun: TextureRect
var _flash: TextureRect
var _screen_flash: ColorRect
var _bar: Control
var _shell_label: Label
var _health_label: Label
var _gem_icon: TextureRect
var _gem_label: Label
var _face: TextureRect
var _pips: Array[TextureRect] = []
var _shells: int = 8
var _has_gem: bool = false
var _bob_t: float = 0.0
var _kick: float = 0.0
var _pump_until: float = -1.0
var _pump_from: float = -1.0
var _flash_until: float = -1.0
var _clock: float = 0.0
var _look: int = 0
var _look_t: float = 0.0
var _mood: int = 0 # 0 normal, 3 ouch, 4 happy
var _mood_until: float = 0.0
var _crosshair: Control

func _ready() -> void:
	layer = 7
	if ResourceLoader.exists(FONT_PATH):
		_font = load(FONT_PATH) as Font
	_build_weapon()
	_build_bar()
	set_shells(_shells)
	set_gem(false)

# ---------------------------------------------------------------- weapon view

func _build_weapon() -> void:
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	_screen_flash = ColorRect.new()
	_screen_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen_flash.color = Color(1.0, 0.86, 0.6, 0.0)
	_screen_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(_screen_flash)
	_flash = TextureRect.new()
	_flash.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_flash.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_flash.stretch_mode = TextureRect.STRETCH_SCALE
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.visible = false
	holder.add_child(_flash)
	_gun = TextureRect.new()
	_gun.texture = Sprites.frame("shotgun", 0)
	_gun.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_gun.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_gun.stretch_mode = TextureRect.STRETCH_SCALE
	_gun.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(_gun)
	# small dot crosshair
	_crosshair = Control.new()
	_crosshair.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(_crosshair)
	for r in [Rect2(-2, -2, 4, 4), Rect2(-12, -1, 6, 2), Rect2(6, -1, 6, 2), Rect2(-1, -12, 2, 6), Rect2(-1, 6, 2, 6)]:
		var dot := ColorRect.new()
		dot.position = r.position
		dot.size = r.size
		dot.color = Color(1.0, 0.92, 0.7, 0.85)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_crosshair.add_child(dot)
	_place_weapon(Vector2.ZERO)

func _place_weapon(offset: Vector2) -> void:
	var vp := get_viewport().get_visible_rect().size
	var gw := 150.0 * weapon_scale
	var gh := 112.0 * weapon_scale
	var x := vp.x * 0.5 - gw * 0.5 + offset.x
	var y := vp.y - bar_height - gh + 40.0 * weapon_scale + offset.y # the receiver tucks in behind the status bar, clear of the crosshair
	_gun.position = Vector2(x, y)
	_gun.size = Vector2(gw, gh)
	var fs := 120.0 * weapon_scale * 1.25 * flash_scale
	# the muzzle sits at (75, 15) in the 150 x 112 art; the flash's hot core is at (60, 74) of its 120 x 120 art
	_flash.size = Vector2(fs, fs)
	_flash.position = Vector2(x + 75.0 * weapon_scale - fs * 0.5, y + 15.0 * weapon_scale - fs * (74.0 / 120.0))

# ---------------------------------------------------------------- status bar

func _panel(parent: Control, rect: Rect2) -> Panel:
	var p := Panel.new()
	p.position = rect.position
	p.size = rect.size
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.035, 0.04, 0.055)
	sb.border_width_left = 3
	sb.border_width_top = 3
	sb.border_width_right = 3
	sb.border_width_bottom = 3
	sb.border_color = Color(0.02, 0.02, 0.03)
	sb.border_blend = false
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	# lit lower-right edge: the panel reads as sunk into the plate
	for e in [Rect2(0.0, rect.size.y - 3.0, rect.size.x, 3.0), Rect2(rect.size.x - 3.0, 0.0, 3.0, rect.size.y)]:
		var edge := ColorRect.new()
		edge.position = e.position
		edge.size = e.size
		edge.color = Color(0.42, 0.45, 0.52)
		edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(edge)
	return p

func _label(parent: Control, rect: Rect2, text: String, size: int, col: Color, align: int = HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.position = rect.position
	l.size = rect.size
	l.text = text
	if _font != null:
		l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.03))
	l.add_theme_constant_override("outline_size", 6)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func _icon(parent: Control, tex: Texture2D, rect: Rect2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.position = rect.position
	t.size = rect.size
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(t)
	return t

func _build_bar() -> void:
	var h := bar_height
	var plate := TextureRect.new()
	plate.texture = Sprites.scaled("hud_tile", 4)
	plate.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	plate.stretch_mode = TextureRect.STRETCH_TILE
	plate.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	plate.offset_top = -h
	plate.offset_bottom = 0.0
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(plate)
	# everything on the bar is laid out around the screen centre, so it stays put on wider windows
	_bar = Control.new()
	_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_bar.offset_top = -h
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bar)
	var pad := 8.0
	var ph := h - pad * 2.0
	# SHELLS: big number + one pip per shell
	var shells := _panel(_bar, Rect2(-600.0, pad, 372.0, ph))
	_label(shells, Rect2(8.0, 2.0, 120.0, 26.0), "SHELLS", 18, Color(0.95, 0.7, 0.3))
	_shell_label = _label(shells, Rect2(8.0, 22.0, 120.0, ph - 24.0), "8", 52, Color(1.0, 0.78, 0.3))
	var n := maxi(magazine_size, 1)
	var pw := minf(24.0, 216.0 / float(n))
	for i in n:
		_pips.append(_icon(shells, Sprites.frame("shell_pip", 0), Rect2(138.0 + i * (pw + 3.0), (ph - pw * 2.0) * 0.5, pw, pw * 2.0)))
	# GEM slot
	var gem := _panel(_bar, Rect2(-216.0, pad, 150.0, ph))
	_gem_icon = _icon(gem, Sprites.frame("gem_icon", 1), Rect2(12.0, (ph - 72.0) * 0.5, 56.0, 72.0))
	_gem_label = _label(gem, Rect2(70.0, 0.0, 76.0, ph), "GEM\nMISSING", 15, Color(0.55, 0.6, 0.58))
	# helmet face
	var face := _panel(_bar, Rect2(-54.0, 2.0, 108.0, h - 4.0))
	_face = _icon(face, Sprites.frame("face", 0), Rect2(6.0, 2.0, 96.0, 96.0))
	# HEALTH
	var health := _panel(_bar, Rect2(66.0, pad, 300.0, ph))
	_label(health, Rect2(0.0, 2.0, 300.0, 26.0), "HEALTH", 18, Color(0.55, 0.95, 0.8))
	_health_label = _label(health, Rect2(0.0, 22.0, 300.0, ph - 24.0), "100%", 52, Color(0.5, 1.0, 0.8))
	# small readable control strip on the right panel
	var keys := _panel(_bar, Rect2(378.0, pad, 222.0, ph))
	_label(keys, Rect2(0.0, 0.0, 222.0, ph), "LMB  SHOTGUN\nRMB  LIGHT BLADE", 15, Color(0.7, 0.74, 0.82))

# ---------------------------------------------------------------- driven by the car

func set_shells(n: int) -> void:
	_shells = n
	if _shell_label == null:
		return
	_shell_label.text = str(n)
	_shell_label.add_theme_color_override("font_color", Color(1.0, 0.78, 0.3) if n > 2 else (Color(1.0, 0.45, 0.2) if n > 0 else Color(0.9, 0.2, 0.15)))
	for i in _pips.size():
		_pips[i].texture = Sprites.frame("shell_pip", 0 if i < n else 1)

func set_gem(has: bool) -> void:
	_has_gem = has
	if _gem_icon == null:
		return
	_gem_icon.texture = Sprites.frame("gem_icon", 0 if has else 1)
	_gem_label.text = "GEM\nHELD" if has else "GEM\nMISSING"
	_gem_label.add_theme_color_override("font_color", Color(0.45, 1.0, 0.55) if has else Color(0.55, 0.6, 0.58))

## Muzzle flash, recoil kick and the pump stroke.
func fire() -> void:
	_flash.texture = Sprites.frame("flash", randi() % 2)
	_flash.flip_h = randf() < 0.5
	_flash_until = _clock + flash_time
	_flash.visible = true
	_screen_flash.color.a = 0.22
	_kick = 1.0
	_pump_from = _clock + pump_delay
	_pump_until = _pump_from + pump_time

func show_ouch() -> void:
	_mood = 3
	_mood_until = _clock + 0.7

func show_happy(seconds: float = 1.4) -> void:
	if _mood == 3 and _clock < _mood_until:
		return
	_mood = 4
	_mood_until = _clock + seconds

func set_weapon_visible(v: bool) -> void:
	_gun.visible = v
	_crosshair.visible = v
	if not v:
		_flash.visible = false

func _process(delta: float) -> void:
	_clock += delta
	# weapon: walk bob, recoil kick, pump stroke
	var speed := 0.0
	if player != null and is_instance_valid(player):
		var v: Vector3 = player.get("velocity")
		speed = Vector2(v.x, v.z).length()
	var moving := clampf(speed / 6.0, 0.0, 1.4)
	_bob_t += delta * (5.0 + 5.0 * moving)
	var bob := Vector2(sin(_bob_t * 0.5), absf(cos(_bob_t * 0.5))) * weapon_bob * moving
	_kick = move_toward(_kick, 0.0, delta * 5.5)
	var kick_off := Vector2(0.0, 46.0 * _kick * _kick * weapon_scale / 3.0)
	var pumping := _clock >= _pump_from and _clock < _pump_until
	var pump_off := Vector2(0.0, 14.0 * weapon_scale / 3.0) if pumping else Vector2.ZERO
	_gun.texture = Sprites.frame("shotgun", 1 if pumping else 0)
	_place_weapon(bob + kick_off + pump_off)
	if _flash.visible and _clock >= _flash_until:
		_flash.visible = false
	_screen_flash.color.a = move_toward(_screen_flash.color.a, 0.0, delta * 1.8)
	# health read-out
	var f := PlayerHealth.fraction()
	_health_label.text = "%d%%" % int(ceil(f * 100.0))
	_health_label.add_theme_color_override("font_color", Color(0.5, 1.0, 0.8) if f > 0.6 else (Color(1.0, 0.85, 0.35) if f > 0.3 else Color(1.0, 0.35, 0.25)))
	# face: glances around, winces when hurt, grins on a pickup; more battered at low health
	var tier := 0 if f > 0.66 else (1 if f > 0.33 else 2)
	if PlayerHealth.is_dead:
		_face.texture = Sprites.frame("face", 15)
		return
	if _mood != 0 and _clock >= _mood_until:
		_mood = 0
	_look_t -= delta
	if _look_t <= 0.0:
		_look_t = randf_range(0.6, 1.8)
		_look = [0, 0, 1, 2][randi() % 4]
	_face.texture = Sprites.frame("face", tier * 5 + (_mood if _mood != 0 else _look))
