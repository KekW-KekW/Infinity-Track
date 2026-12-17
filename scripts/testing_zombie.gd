extends "res://scripts/zombie_enemy.gd"
## Test Zombie for the cheat-only Testing Room (testing_room_1.gd). A normal Zombie Car enemy (zombie_enemy.gd: same model,
## walk, wind-up and swipe) with an unlimited HP pool: it never dies, so it drops no Data Chips, and every hit pops a floating
## damage number above it. `enemy_element` feeds the Elements autoload, so the 1.5x advantage, Chill / Shatter and Poison
## work on it like on any enemy. Tunables are pushed in by the car before add_child.

## Floating damage numbers on each hit.
var show_damage_numbers: bool = true
var damage_number_lifetime: float = 0.9
var damage_number_rise: float = 1.1
var damage_number_color: Color = Color(1.0, 0.86, 0.35)
var damage_number_size: int = 72
var font: Font

## The HP pool is refilled to this after every hit (only matters for the enemy health bar, if one is shown).
const POOL := 1000000000.0

func _on_ready_done() -> void:
	super._on_ready_done()
	hp = POOL

func _on_hit() -> void:
	super._on_hit()
	var dealt := POOL - hp
	hp = POOL # unlimited: never reaches 0, so _die() never runs
	if show_damage_numbers and dealt > 0.0:
		_pop_number(dealt)

func _pop_number(amount: float) -> void:
	if get_parent() == null:
		return
	var l := Label3D.new()
	l.text = str(int(round(amount))) if absf(amount - round(amount)) < 0.05 else "%.1f" % amount
	l.font_size = damage_number_size
	l.pixel_size = 0.005
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.modulate = damage_number_color
	l.outline_size = 12
	l.outline_modulate = Color(0.1, 0.02, 0.0, 0.9)
	if font != null:
		l.font = font
	get_parent().add_child(l)
	l.global_position = get_hit_center() + Vector3(randf_range(-0.3, 0.3), 1.0, randf_range(-0.1, 0.1))
	var tw := l.create_tween().set_parallel(true)
	tw.tween_property(l, "global_position:y", l.global_position.y + damage_number_rise, damage_number_lifetime).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(l, "modulate:a", 0.0, damage_number_lifetime * 0.5).set_delay(damage_number_lifetime * 0.5)
	tw.chain().tween_callback(l.queue_free)
