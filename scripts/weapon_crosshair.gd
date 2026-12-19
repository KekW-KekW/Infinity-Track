extends Control
## Aimed-weapon crosshair (bow first): a solid dot inside an empty circle, drawn with a soft dark outline so it reads on
## bright and dark rooms alike. WeaponArchetypeCombat places it each frame; look values come from WeaponSpecials.

var specials: Node
var _at: Vector2 = Vector2.ZERO
var _draw_k: float = 0.0
## Sniper scope amount (0 = off, 1 = fully scoped): draws the dark scope rim and fine reticle lines.
var scope_k: float = 0.0
## Staff aim focus (spell_system.gd keeps the crosshair up while a staff is held): -1 = not a staff, 0 = staff held,
## 1 = right-click held. Four ticks sit around the ring and close in as the aim focuses.
var staff_aim_k: float = -1.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false

## Screen point the crosshair sits on, and how far the draw is (0..1, tightens the ring a little while drawing).
func place(at: Vector2, draw_k: float) -> void:
	_at = at
	_draw_k = draw_k
	queue_redraw()

func _v(key: String, fallback: Variant) -> Variant:
	var v: Variant = specials.get(key) if specials != null else null
	return fallback if v == null else v

func _draw() -> void:
	if scope_k > 0.05:
		var vp := get_viewport_rect().size
		var rad: float = vp.y * float(_v("scope_circle_fraction", 0.46))
		var rim: Color = _v("scope_rim_color", Color(0, 0, 0, 0.94))
		rim.a *= clampf(scope_k, 0.0, 1.0)
		var big := vp.length()
		draw_arc(_at, rad + big * 0.5, 0.0, TAU, 96, rim, big, true)  # everything outside the lens goes dark
		var lens := rim
		lens.a *= 0.55
		draw_arc(_at, rad, 0.0, TAU, 96, lens, 6.0, true)           # lens edge
		var ln: Color = _v("scope_line_color", Color(0.05, 0.05, 0.05, 0.9))
		ln.a *= scope_k
		for s in [-1.0, 1.0]:
			draw_line(_at + Vector2(s * rad, 0), _at + Vector2(s * 22.0, 0), ln, 2.0, true)
			draw_line(_at + Vector2(0, s * rad), _at + Vector2(0, s * 22.0), ln, 2.0, true)
	var r: float = float(_v("crosshair_radius", 13.0)) * lerpf(1.0, 0.8, _draw_k)
	var w: float = float(_v("crosshair_ring_width", 2.0))
	var dot: float = float(_v("crosshair_dot_radius", 2.4))
	var col: Color = _v("crosshair_color", Color(1, 1, 1, 0.92))
	var outline: Color = _v("crosshair_outline_color", Color(0, 0, 0, 0.55))
	draw_arc(_at, r, 0.0, TAU, 64, outline, w + 2.0, true)
	draw_arc(_at, r, 0.0, TAU, 64, col, w, true)
	draw_circle(_at, dot + 1.0, outline)
	draw_circle(_at, dot, col)
	if staff_aim_k >= 0.0:
		var gap := lerpf(r + 12.0, r + 3.0, clampf(staff_aim_k, 0.0, 1.0))
		var tick := lerpf(5.0, 8.0, clampf(staff_aim_k, 0.0, 1.0))
		for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(_at + d * gap, _at + d * (gap + tick), outline, w + 2.0, true)
			draw_line(_at + d * gap, _at + d * (gap + tick), col, w, true)
