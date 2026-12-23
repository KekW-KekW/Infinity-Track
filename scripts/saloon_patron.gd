extends "res://scripts/cowboy_enemy.gd"
## Saloon patron (Western Car): an off-duty robot who sits with a drink in hand. Scenery only, never an enemy: it does
## not join the "blade_target" group, has no health bar, never shoots and is not counted for the EXIT.
##
## The body is the Robotic Cowboy's rigged build (code-built parts on the spaceman_combat.glb skeleton) without the
## revolver and without the long coat tails, which would hang through the seat. The clips are Mixamo's "Sitting
## Drinking", "Sitting Idle", "Sitting Talking" and "Sitting Laughing", baked onto the rig by
## scripts/tools/build_saloon_patron_animations.gd into animations/saloon_patron.
##
## Place the node on the floor under the seat, facing where the patron looks; the seat itself should be about
## seat_height_for(patron_height) tall (western_car_1.gd builds kegs and a bench that size).

const PATRON_CLIP_DIR := "res://animations/saloon_patron/"
## Seat height in metres that fits a patron of 1.0 m; multiply by patron_height.
const SEAT_PER_METRE := 0.19

@export_group("Patron")
## Standing height of this patron in metres (the cowboys are 2.0).
@export var patron_height: float = 1.9
## What is in the right hand.
@export_enum("Whiskey bottle", "Tin mug", "Coolant can") var drink_kind: int = 0
## Seconds of sitting about between two drinks (a random time in this range; at most the idle clip's 6.4 s).
@export var sip_gap_min: float = 1.5
@export var sip_gap_max: float = 5.5
## Chance that the pause between two drinks is spent talking or laughing instead of sitting still.
@export_range(0.0, 1.0, 0.05) var chatter_chance: float = 0.45
## Longest stretch of the talking clip played in one go, in seconds.
@export var talk_time_max: float = 8.0
## Cross-fade between two seated clips, in seconds.
@export var clip_blend: float = 0.5
## How far the body is lifted so the boots rest on the floor while seated, as a share of patron_height.
@export var seat_foot_lift: float = 0.023
## Drink colours.
@export var bottle_color: Color = Color(0.5, 0.27, 0.07)
@export var coolant_color: Color = Color(0.25, 0.95, 1.0)

var _p_drink: StringName = &""
var _p_idle: StringName = &""
var _p_talk: StringName = &""
var _p_laugh: StringName = &""
var _p_left: float = 0.0
var _p_drinking: bool = false
var _p_rng := RandomNumberGenerator.new()

static func seat_height_for(height: float) -> float:
	return SEAT_PER_METRE * height

func _ready() -> void:
	cowboy_height = patron_height
	_coat_tails = false
	_rig = Node3D.new()
	add_child(_rig)
	_build_placeholder()
	_rig.position.y = seat_foot_lift * patron_height
	_p_rng.seed = int(get_instance_id()) * 2654435761 + 97
	# start somewhere inside a drink or a pause, so a row of patrons is not in step
	if _p_rng.randf() < 0.5:
		_play_seated(_p_drink, _p_rng.randf() * 0.7, -1.0, 0.0)
		_p_drinking = true
	else:
		_play_seated(_p_idle, _p_rng.randf() * 0.5, -1.0, 0.0)

## Patrons only run their own seated loop (none of the enemy update, damage or death code).
func _process(delta: float) -> void:
	if _anim == null:
		return
	_p_left -= delta
	if _p_left > 0.0:
		return
	if _p_drinking:
		_p_drinking = false
		var roll := _p_rng.randf()
		if roll < chatter_chance * 0.5 and _p_laugh != &"":
			_play_seated(_p_laugh)
		elif roll < chatter_chance and _p_talk != &"":
			_play_seated(_p_talk, 0.0, _p_rng.randf_range(talk_time_max * 0.5, talk_time_max))
		else:
			_play_seated(_p_idle, 0.0, _p_rng.randf_range(sip_gap_min, maxf(sip_gap_max, sip_gap_min)))
	else:
		_p_drinking = true
		_play_seated(_p_drink)

## Plays `clip` from `from_share` of its length for `time` seconds (the rest of the clip when `time` is 0 or less).
## `blend` below 0 uses clip_blend; 0 snaps (used for the first pose, so nobody is seen sitting down).
func _play_seated(clip: StringName, from_share: float = 0.0, time: float = -1.0, blend: float = -1.0) -> void:
	if _anim == null or clip == &"":
		_p_left = 1.0
		return
	var ln := _clip_len(clip)
	var start := clampf(from_share, 0.0, 0.95) * ln
	var bl := clip_blend if blend < 0.0 else blend
	if bl <= 0.0:
		_anim.stop()
	_anim.play(clip, bl)
	if start > 0.0 or bl <= 0.0:
		_anim.seek(start, true)
	_p_left = (ln - start) if time <= 0.0 else minf(time, ln - start)
	_p_left = maxf(_p_left - clip_blend * 0.5, 0.3)

func _patron_clip(file: String) -> StringName:
	var path := PATRON_CLIP_DIR + file + ".res"
	if _anim == null or not ResourceLoader.exists(path):
		return &""
	var a := load(path) as Animation
	if a == null:
		return &""
	if not _anim.has_animation_library(&"patron"):
		_anim.add_animation_library(&"patron", AnimationLibrary.new())
	var lib := _anim.get_animation_library(&"patron")
	if not lib.has_animation(StringName(file)):
		lib.add_animation(StringName(file), a)
	return StringName("patron/" + file)

func _setup_clips() -> void:
	_p_idle = _patron_clip("sitting_idle")
	_p_drink = _patron_clip("sitting_drinking")
	_p_talk = _patron_clip("sitting_talking")
	_p_laugh = _patron_clip("sitting_laughing")
	if _p_idle == &"":
		_p_idle = _first(["crouch_idle", "idle"]) # clean fallback if the baked clips are missing
		push_warning("saloon_patron: seated clips missing in " + PATRON_CLIP_DIR)
	if _p_drink == &"":
		_p_drink = _p_idle
	_c_rest = _p_idle
	_c_idle = _p_idle

func _make_materials() -> void:
	super()
	_mats["glass"] = _mat(bottle_color, 0.12, 0.2)
	_mats["label"] = _mat(Color(0.86, 0.8, 0.62), 0.9, 0.0)
	_mats["cork"] = _mat(Color(0.33, 0.22, 0.12), 0.95, 0.0)
	_mats["tin"] = _mat(Color(0.56, 0.57, 0.58), 0.38, 0.9)
	_mats["foam"] = _mat(Color(0.93, 0.9, 0.8), 0.95, 0.0)
	_mats["coolant"] = _mat(coolant_color, 0.3, 0.0, coolant_color, 2.4)

## Takes the place of the cowboy's revolver: the drink held in the right fist (its top on the thumb side).
func _build_gun() -> void:
	var u := _u
	var w := _joint("RightHand")
	var grip := w + Vector3(-0.08 * u, -0.03 * u, 0.0)
	var up := Basis(Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, 1.0), Vector3(0.0, -1.0, 0.0)) # the drink's own up = the rest pose's +Z
	var g := Geo.new()
	match drink_kind:
		1: # tin mug: rolled rim, brass bands, a head of foam and a handle on the outer side
			var o := grip + Vector3(0.0, 0.0, -0.036 * u)
			g.lathe("tin", o, Geo.prof([0.0, 0.0, 0.026, 0.0, 0.028, 0.004, 0.0285, 0.07, 0.03, 0.074, 0.03, 0.078, 0.0255, 0.078, 0.0255, 0.012, 0.0, 0.012], u), 12, up)
			g.lathe("brass", o, Geo.prof([0.0288, 0.012, 0.0296, 0.014, 0.0296, 0.02, 0.0288, 0.022], u), 12, up)
			g.lathe("brass", o, Geo.prof([0.0288, 0.056, 0.0296, 0.058, 0.0296, 0.064, 0.0288, 0.066], u), 12, up)
			g.lathe("foam", o, Geo.prof([0.0, 0.07, 0.0255, 0.07, 0.024, 0.08, 0.014, 0.085, 0.0, 0.086], u), 10, up)
			var pts := PackedVector3Array()
			for i in 7:
				var a := PI * float(i) / 6.0
				pts.append(o + Vector3(-(0.028 + sin(a) * 0.022) * u, 0.0, (0.042 + cos(a) * 0.022) * u))
			g.sweep("tin", pts, 0.005 * u, 5)
		2: # coolant can: gunmetal shell, glowing level window, ring pull
			var o2 := grip + Vector3(0.0, 0.0, -0.04 * u)
			g.lathe("gun", o2, Geo.prof([0.0, 0.0, 0.021, 0.0, 0.024, 0.006, 0.024, 0.078, 0.021, 0.086, 0.017, 0.088, 0.0, 0.088], u), 12, up)
			g.lathe("coolant", o2, Geo.prof([0.0245, 0.024, 0.0252, 0.026, 0.0252, 0.058, 0.0245, 0.06], u), 12, up)
			g.lathe("brass", o2, Geo.prof([0.0245, 0.066, 0.0252, 0.068, 0.0252, 0.072, 0.0245, 0.074], u), 12, up)
			g.lathe("brass", o2, Geo.prof([0.006, 0.088, 0.009, 0.09, 0.006, 0.092], u), 8, up)
		_: # whiskey bottle: amber glass, paper label, cork
			var o3 := grip + Vector3(0.0, 0.0, -0.05 * u)
			g.lathe("glass", o3, Geo.prof([0.0, 0.0, 0.02, 0.0, 0.022, 0.005, 0.022, 0.078, 0.016, 0.096, 0.0085, 0.108, 0.0085, 0.136, 0.0105, 0.138, 0.0105, 0.144, 0.0, 0.144], u), 12, up)
			g.lathe("label", o3, Geo.prof([0.0226, 0.022, 0.0232, 0.024, 0.0232, 0.062, 0.0226, 0.064], u), 12, up)
			g.lathe("cork", o3, Geo.prof([0.0, 0.142, 0.0075, 0.142, 0.0085, 0.154, 0.0, 0.156], u), 8, up)
	g.commit(_socket("RightHand"), _mats)
