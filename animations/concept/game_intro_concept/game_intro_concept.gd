extends Node
## CONCEPT ONLY (not wired into the game). Previews the game intro: 0.0-7.0s build-up shots on "Train Title Intro",
## the beat drop, the infinity track logo pop-out and the live hub overview.
## It runs an instance of the real hub scene (hub.gd / hub.tscn are not changed), with the menu buttons made click-through.
## Preview: open game_intro_concept.tscn and press F6 (Run Current Scene).

@export var stage_in_animations_only: bool = true
@export_range(1.0, 20.0, 0.1) var game_intro_beat_drop_time: float = 7.0

const HUB := "res://scenes/hub.tscn"

var hub: Node3D


func _ready() -> void:
	if stage_in_animations_only and get_tree().current_scene != self:
		return
	var elements := get_node_or_null("/root/Elements")
	if elements != null and elements.get("_layer") != null:
		(elements.get("_layer") as CanvasLayer).visible = false # no room banner over the preview
	Engine.set_meta("infinity_train_return_to_hub", false) # always play the full intro
	hub = (load(HUB) as PackedScene).instantiate() as Node3D
	hub.set("beat_drop_time", game_intro_beat_drop_time)
	add_child(hub)
	# Review only: the menu is shown but cannot start a run from here.
	var menu := hub.get("menu_buttons_box") as Control
	if menu != null:
		for b in menu.get_children():
			if b is Button:
				(b as Button).mouse_filter = Control.MOUSE_FILTER_IGNORE
				(b as Button).focus_mode = Control.FOCUS_NONE
