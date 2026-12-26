extends "res://scripts/car_base.gd"
## Horse Car, "TECHNO DERBY" (a Mystery car). The player starts in the saddle of a techno horse in the starting
## gate of a 12-horse field inside a full race stadium. Every horse follows a set path: out of the chute, past the
## stands, one lap of the dirt oval and through the finish arch.
## The only way to gain ground is to kick during the quick-time prompts: 15 prompts, each a random key of
## G O F A S T E R, each open for 0.8 s. Misses decide the place: 0 = 1st, 1 = 2nd, 2-3 = 3rd, 4+ = 4th or worse.
## The Data Chips paid for 1st / 2nd / 3rd are set in data_chips.gd. The EXIT gate opens after the finish, whatever
## the place. Stadium, horses, crowd and sounds are all built in code (techno_horse_model.gd is the horse).

const HorseModel := preload("res://scripts/techno_horse_model.gd")
const DetailKit := preload("res://scripts/surface_detail_kit.gd")
enum Phase { INTRO, COUNTDOWN, RACING, COASTING, DONE, PHOTO }
const SR := 22050.0

@export_group("Race")
## Horses in the field, the player included (11 rivals by default).
@export_range(2, 12) var horse_count: int = 12
## Starting gate of the player (1 = on the inner rail).
@export_range(1, 12) var player_gate: int = 6
## Metres per second every horse runs without any kick.
@export var race_base_speed: float = 16.5
## Metres gained by one successful kick.
@export var kick_boost_distance: float = 6.0
## Seconds over which a kick's burst of speed plays out.
@export var kick_boost_time: float = 1.2
## Seconds the field needs to reach full speed out of the gate.
@export var launch_time: float = 0.9
## Seconds of stadium fly-in before the countdown.
@export var intro_time: float = 2.6
@export var countdown_step: float = 0.75
## Metres the horses take to pull up after the finish line.
@export var runout_distance: float = 34.0
## Seconds after the player's finish by which the rest of the field has crossed the line (stragglers drive on).
@export var finish_gather_time: float = 2.0
## Metres covered by one gallop stride (drives the leg animation).
@export var gallop_stride_metres: float = 6.4
## How far horses lean into the turns, in degrees.
@export var turn_lean_deg: float = 7.0
@export_group("Quick-Time Kicks")
@export var qte_count: int = 15
## Seconds each prompt stays open.
@export var qte_window: float = 0.8
## Seconds after the gate opens before the first prompt.
@export var qte_first_delay: float = 2.6
## Random shift of each prompt's moment, in seconds.
@export var qte_spacing_jitter: float = 0.45
## Pressing one of the other prompt letters counts as a miss.
@export var qte_wrong_key_counts_as_miss: bool = true
## The letters a prompt can ask for.
## Where the key prompt sits, measured from the middle of the screen (up is negative), so it never covers your horse.
@export var qte_prompt_offset: Vector2 = Vector2(0.0, -292.0)
@export var qte_keys: PackedStringArray = PackedStringArray(["G", "O", "F", "A", "S", "T", "E", "R"])
@export_group("Placement")
## One entry per rival: how many misses it is "worth". A rival at 0.5 loses to a perfect run and beats any run with
## a miss; one at 3.5 beats runs with 4+ misses. The defaults give 0 misses = 1st, 1 = 2nd, 2-3 = 3rd, 4+ = 4th+.
@export var rival_miss_marks: PackedFloat32Array = PackedFloat32Array([0.5, 1.5, 3.5, 4.5, 5.5, 6.5, 7.5, 8.5, 9.5, 10.5, 11.5])
## How much a rival may run ahead of or behind its even pace mid-race (share of the distance).
@export var rival_pace_swing: float = 0.045
@export_group("Track")
@export var straight_length: float = 150.0
@export var turn_radius: float = 48.0
@export var track_width: float = 21.0
## Length of the start chute that feeds the home straight.
@export var chute_length: float = 85.0
## Gate distance from the back end of the chute.
@export var gate_setback: float = 12.0
## Finish line distance before the end of the home straight.
@export var finish_before_turn: float = 62.0
@export var lane_spacing_gate: float = 1.55
@export var lane_spacing_race: float = 1.3
## Sideways shift of the pack once it settles (negative = toward the inner rail).
@export var race_lane_shift: float = -1.4
@export var turf_course_width: float = 10.0
@export var rail_post_spacing: float = 3.0
@export_group("Stadium")
## Paved strip between the outer rail and the grandstand.
@export var apron_depth: float = 10.0
@export var stand_lower_rows: int = 13
@export var stand_upper_rows: int = 10
## Share of the seats that hold a spectator.
@export_range(0.0, 1.0, 0.01) var crowd_fill: float = 0.93
@export var crowd_spacing: float = 0.62
## Crowd excitement while nothing special happens (0 calm .. 1 wild).
@export_range(0.0, 1.0, 0.01) var crowd_base_cheer: float = 0.4
@export var tree_count: int = 90
## Distance haze (0 = none). Higher washes out the far side of the track.
@export var haze_density: float = 0.0006
## How far the grass runs past the track on every side, in metres.
@export var ground_margin: float = 1500.0
@export var sky_top_color: Color = Color(0.13, 0.33, 0.7)
@export var sky_horizon_color: Color = Color(0.74, 0.82, 0.9)
@export var sun_color: Color = Color(1.0, 0.9, 0.76)
@export var sun_energy: float = 1.25
@export var sun_height_deg: float = 26.0
@export var sun_yaw_deg: float = 215.0
@export_group("Surface Detail")
## Material / lighting pass from surface_detail_kit.gd (visual only). Master switch.
@export var surface_detail_enabled: bool = true
## 0 = off, 1 = low, 2 = high.
@export_range(0, 2) var detail_quality_tier: int = 2
@export var noise_scale: float = 1.0
@export_range(1, 6) var noise_octaves: int = 4
@export var noise_seed: int = 1337
@export_range(0.0, 1.0, 0.01) var albedo_variation_strength: float = 0.25
@export var normal_bump_strength: float = 1.0
@export_range(0.0, 1.0, 0.01) var roughness_base: float = 0.6
@export_range(0.0, 1.0, 0.01) var roughness_variation: float = 0.25
@export_range(0.0, 1.0, 0.01) var kart_paint_roughness: float = 0.3
@export_range(0.0, 1.0, 0.01) var ao_texture_strength: float = 0.6
@export var ssao_enabled: bool = true
@export var ssao_radius: float = 1.2
@export var ssao_intensity: float = 1.5
@export var sun_shadow_enabled: bool = true
## Sun shadow reach in metres (the stands are about 100 m away, so this is wider than the kit default of 80).
@export var shadow_max_distance: float = 120.0
@export var shadow_blur: float = 1.5
@export var sun_angular_distance: float = 0.6
@export_range(1, 4) var shadow_split_count: int = 4
@export var caustics_enabled: bool = true
@export var caustics_speed: float = 0.15
@export var caustics_strength: float = 0.5
@export var caustics_scale: float = 1.0
@export var rim_enabled: bool = true
@export var rim_power: float = 3.0
@export_range(0.0, 1.0, 0.01) var rim_strength: float = 0.6
@export var emission_energy_scale: float = 1.5
@export var glow_enabled: bool = true
@export var glow_intensity: float = 0.8
@export var glow_bloom: float = 0.15
@export var glow_hdr_threshold: float = 1.0
@export var tonemap_aces_enabled: bool = true
@export var tonemap_exposure: float = 1.0
@export var tonemap_white: float = 6.0
## ACES is darker than the Filmic this car used before, so the sun energy is multiplied by this.
@export var aces_sun_compensation: float = 1.15
@export var sss_enabled: bool = true
@export_range(0.0, 1.0, 0.01) var sss_strength: float = 0.35
@export_range(0.0, 1.0, 0.01) var sss_transmittance_boost: float = 0.25
@export_range(0.0, 1.0, 0.01) var horse_coat_dapple_strength: float = 0.3
@export_range(0.0, 1.0, 0.01) var track_rut_depth: float = 0.6
@export_range(0.0, 1.0, 0.01) var kart_scuff_amount: float = 0.4
@export_group("Camera")
@export var cam_back: float = 6.3
@export var cam_height: float = 3.3
## Sideways camera offset (positive = toward the outer rail).
@export var cam_side: float = 1.3
@export var cam_look_ahead: float = 8.0
@export var cam_fov: float = 64.0
## Extra field of view at the peak of a kick.
@export var cam_kick_fov: float = 9.0
@export var cam_follow_speed: float = 7.0
## Camera height and sideways offset while your horse is still in the gate, so the view slips out through your own stall
## instead of through the overhead trusses.
@export var cam_gate_height: float = 2.45
@export var cam_gate_side: float = 0.3
@export_group("Rider")
## Offset of the player's feet from the saddle top (the crouch clip tucks the legs into the saddle).
@export var rider_seat_offset: Vector3 = Vector3(0.0, -0.3, 0.1)
## Forward lean of the rider, in degrees.
@export var rider_lean_deg: float = 20.0
@export var player_horse_scale: float = 1.15
@export var rival_horse_scale: float = 1.12
@export_group("Exit Gate")
## Where the EXIT stands along the home straight, in metres before its end.
@export var exit_before_turn: float = 11.0
@export var exit_gap_width: float = 7.0
@export_group("Audio")
## Crowd / stand noise level. Halved from 0.45 (the old hiss read like rushing water); raise to taste.
@export_range(0.0, 2.0, 0.01) var crowd_volume: float = 0.225
## Player's own hoofbeats (one thud per hoof strike, locked to the leg animation).
@export_range(0.0, 2.0, 0.01) var hoof_volume: float = 0.85
## Muffled thunder of the other horses in the field.
@export_range(0.0, 2.0, 0.01) var field_volume: float = 0.3
## Where in one stride each hoof lands (0..1): trailing hind, leading hind + trailing fore, leading fore. Then the airborne gap.
@export var hoof_beat_phases: Array[float] = [0.0, 0.16, 0.31]
@export_range(0.0, 1.0, 0.01) var hoof_pitch_variation: float = 0.12
@export_range(0.0, 1.0, 0.01) var hoof_volume_variation: float = 0.22
@export_range(0.0, 2.0, 0.01) var ui_volume: float = 0.7
@export_group("Photo Finish")
## The race ends the moment 3rd place crosses: 1st, 2nd and 3rd each get a flash + a snapshot from a finish-line camera, then the three photos are laid out as a tilted Polaroid collage.
@export var photo_size: Vector2i = Vector2i(768, 512)
@export var photo_fov: float = 38.0
## Where the finish-line camera stands: metres to the infield side of the horse's lane, and its height.
@export var photo_cam_inset: float = 13.0
@export var photo_cam_height: float = 1.5
@export var photo_flash_time: float = 0.45
## How long the 1st / 2nd photo pops up in the corner.
@export var photo_popup_time: float = 2.2
## The collage closes by itself after this many seconds (any key or click closes it sooner).
@export var photo_view_time: float = 14.0
## Speed (m/s) at which horses that have not crossed yet are brought home after the collage.
@export var photo_gather_speed: float = 30.0
## Collage tilts in degrees (negative = counter-clockwise).
@export var photo_tilt_2nd: float = -25.0
@export var photo_tilt_1st: float = 30.0
@export var photo_tilt_3rd: float = 2.0
@export_group("Race Music")
## Play the Suno race song from GO! and pace the race, the 15 prompts and the track progress to its cues. The default car ambient song is silenced in this car.
@export var music_sync: bool = true
@export_file("*.mp3") var music_path: String = "res://songs/Photo-Finish Derby.mp3"
@export_range(-30.0, 6.0, 0.5) var music_volume_db: float = -4.0
## Song time (s) when the player's horse crosses the line with every prompt hit (the brass finale starts here).
@export var music_finish_time: float = 57.2
## Song cues in seconds (0:11.3 backstretch riser, 0:28.5 solo + snare build, 0:40.2 climax drop) and the race progress (0..1) the horse has reached at each.
@export var music_cue_times: PackedFloat32Array = PackedFloat32Array([0.0, 11.3, 28.5, 40.2, 57.2])
@export var music_cue_progress: PackedFloat32Array = PackedFloat32Array([0.0, 0.20, 0.50, 0.72, 1.0])
## Song time of each of the 15 prompts: 1-3 gate launch, 4-9 backstretch, 10-12 snare build into the final turn, 13-15 climax (15 lands in the 0:51.5 laser-arpeggio sprint).
@export var music_qte_times: PackedFloat32Array = PackedFloat32Array([2.6, 6.0, 9.0, 12.7, 15.6, 18.4, 21.3, 24.2, 27.0, 30.4, 34.3, 38.2, 42.9, 48.0, 53.1])
@export_range(0.0, 0.5, 0.01) var music_qte_jitter: float = 0.15
## Playback-rate nudge that keeps the song's build-up and finish locked to distance: misses slow the song, kicks speed it up, never beyond this.
@export_range(0.0, 0.2, 0.005) var music_max_rate_change: float = 0.06
@export var music_rate_gain: float = 0.15

const RIVAL_LOOKS: Array = [
	# armor, glow a, glow b, saddle cloth, silks, silks trim
	[Color(0.2, 0.21, 0.24), Color(1.0, 0.45, 0.05), Color(1.0, 0.1, 0.1), Color(0.75, 0.1, 0.1), Color(0.85, 0.1, 0.1), Color(1.0, 1.0, 1.0)],
	[Color(0.78, 0.74, 0.62), Color(1.0, 0.85, 0.2), Color(1.0, 0.5, 0.1), Color(0.95, 0.95, 0.95), Color(1.0, 0.85, 0.1), Color(0.1, 0.1, 0.1)],
	[Color(0.36, 0.42, 0.55), Color(0.3, 1.0, 0.4), Color(0.9, 1.0, 0.2), Color(0.1, 0.35, 0.15), Color(0.1, 0.6, 0.25), Color(1.0, 0.9, 0.2)],
	[Color(0.85, 0.87, 0.9), Color(0.4, 0.6, 1.0), Color(0.7, 0.3, 1.0), Color(0.15, 0.2, 0.6), Color(0.15, 0.25, 0.8), Color(1.0, 1.0, 1.0)],
	[Color(0.5, 0.34, 0.24), Color(1.0, 0.3, 0.6), Color(1.0, 0.8, 0.9), Color(0.9, 0.3, 0.6), Color(1.0, 0.4, 0.7), Color(0.2, 0.2, 0.25)],
	[Color(0.14, 0.15, 0.2), Color(0.7, 0.3, 1.0), Color(0.3, 0.9, 1.0), Color(0.3, 0.1, 0.5), Color(0.5, 0.2, 0.8), Color(0.2, 1.0, 0.9)],
	[Color(0.6, 0.62, 0.58), Color(1.0, 1.0, 0.9), Color(1.0, 0.6, 0.2), Color(0.9, 0.5, 0.1), Color(1.0, 0.55, 0.1), Color(0.1, 0.2, 0.5)],
	[Color(0.42, 0.5, 0.48), Color(0.2, 1.0, 0.8), Color(0.2, 0.5, 1.0), Color(0.05, 0.4, 0.45), Color(0.1, 0.7, 0.7), Color(1.0, 0.3, 0.3)],
	[Color(0.7, 0.55, 0.3), Color(1.0, 0.2, 0.2), Color(1.0, 0.8, 0.1), Color(0.1, 0.1, 0.12), Color(0.12, 0.12, 0.14), Color(1.0, 0.8, 0.1)],
	[Color(0.3, 0.3, 0.34), Color(0.6, 1.0, 0.2), Color(0.1, 0.9, 0.5), Color(0.55, 0.8, 0.1), Color(0.6, 0.9, 0.1), Color(0.3, 0.1, 0.5)],
	[Color(0.82, 0.8, 0.84), Color(1.0, 0.35, 0.3), Color(0.4, 0.4, 1.0), Color(0.6, 0.6, 0.65), Color(0.9, 0.9, 0.95), Color(0.9, 0.1, 0.15)],
]

const GROUND_SHADER := """shader_type spatial;
uniform float hl = 75.0;
uniform float rad = 48.0;
uniform float tw = 21.0;
uniform float chute = 85.0;
uniform float finish_x = 13.0;
uniform float turf_w = 10.0;
uniform float pave_far = 115.0;
uniform vec3 dirt_a : source_color = vec3(0.5, 0.36, 0.23);
uniform vec3 dirt_b : source_color = vec3(0.36, 0.25, 0.16);
uniform vec3 turf_a : source_color = vec3(0.2, 0.46, 0.14);
uniform vec3 turf_b : source_color = vec3(0.26, 0.55, 0.18);
uniform vec3 grass_a : source_color = vec3(0.15, 0.34, 0.11);
uniform vec3 grass_b : source_color = vec3(0.24, 0.44, 0.15);
uniform vec3 paving : source_color = vec3(0.57, 0.56, 0.54);
uniform float detail = 1.0;
uniform float rut_depth = 0.6;
uniform float damp_amt = 1.0;
varying vec3 wp;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 4; i++) { s += a * vnoise(p); p *= 2.03; a *= 0.5; }
	return s;
}
float hoof(vec2 q) {
	vec2 c = floor(q);
	vec2 f = fract(q) - 0.5;
	vec2 off = vec2(hash(c * 1.7 + 3.1), hash(c * 2.3 + 7.9)) - 0.5;
	vec2 d = (f - off * 0.5) * vec2(1.0, 1.3);
	float ring = smoothstep(0.26, 0.16, length(d));
	float notch = smoothstep(0.1, 0.2, length(d - vec2(0.0, -0.13)));
	return step(0.62, hash(c)) * ring * notch;
}
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wp.xz;
	vec2 q = vec2(max(abs(p.x) - hl, 0.0), p.y);
	float lat = length(q) - rad;
	float d_oval = abs(lat) - tw * 0.5;
	float d_chute = max(abs(p.y - rad) - tw * 0.5, max(-hl - chute - p.x, p.x + hl));
	float d_dirt = min(d_oval, d_chute);
	float lat_c = d_chute < d_oval ? p.y - rad : lat;
	float n1 = fbm(p * 0.22);
	float n2 = fbm(p * 1.7);
	float n3 = fbm(p * 9.0);
	vec3 col = mix(grass_a, grass_b, n1) * (0.84 + 0.3 * n3);
	float rough = 0.95;
	// turf course inside the dirt oval, mown in rings
	float t_in = -lat - tw * 0.5 - 1.6;
	if (t_in > 0.0 && t_in < turf_w) {
		float ring = step(0.5, fract(t_in / 2.5));
		col = mix(turf_a, turf_b, ring) * (0.86 + 0.26 * n3);
		col = mix(col, vec3(0.9), (1.0 - smoothstep(0.08, 0.14, min(t_in, turf_w - t_in))) * 0.7);
	}
	// paved apron between the outer rail and the stands
	float paved = 0.0;
	if (p.y > rad + tw * 0.5 + 1.1 && p.y < pave_far && abs(p.x) < hl + 30.0 && d_dirt > 1.1) {
		vec2 g = abs(fract(p / 2.4) - 0.5);
		float joint = smoothstep(0.47, 0.5, max(g.x, g.y));
		col = paving * (0.9 + 0.18 * n2) * (1.0 - 0.3 * joint) * (0.94 + 0.12 * n3);
		rough = 0.78;
		paved = 1.0;
	}
	// harrowed dirt
	float edge = smoothstep(0.3, -0.3, d_dirt + (n2 - 0.5) * 0.6);
	float furrow = 0.5 + 0.5 * sin(lat_c * 6.2831 / 0.42 + n2 * 3.0);
	vec3 dirt = mix(dirt_b, dirt_a, n1 * 0.6 + n2 * 0.4) * (0.82 + 0.18 * furrow) * (0.86 + 0.28 * n3);
	dirt *= 1.0 - 0.13 * smoothstep(tw * 0.1, -tw * 0.45, lat_c);
	col = mix(col, dirt, edge);
	rough = mix(rough, 1.0, edge);
	// ---- surface detail (surface_detail_kit): lane ruts, hoof prints, damp inner edge, grass clumps and blades
	float lane = 0.5 + 0.5 * sin(lat_c * 6.2831 / 1.9 + n1 * 5.0);
	float ruts = (0.65 * lane + 0.35 * furrow) * edge;
	float prints = hoof(vec2(p.x * 0.7, lat_c * 0.55)) * edge;
	float blades = (vnoise(p * 13.0) * 0.6 + vnoise(p * 29.0) * 0.4) * (1.0 - edge) * (1.0 - paved);
	float height = (ruts * rut_depth * 0.05 - prints * 0.035 + blades * 0.025) * detail;
	vec2 dpx = dFdx(wp.xz);
	vec2 dpy = dFdy(wp.xz);
	float dhx = dFdx(height);
	float dhy = dFdy(height);
	float det = dpx.x * dpy.y - dpx.y * dpy.x;
	vec2 grad = vec2(0.0);
	if (abs(det) > 1e-9) { grad = vec2(dhx * dpy.y - dhy * dpx.y, dpx.x * dhy - dpy.x * dhx) / det; }
	float nfade = clamp(1.0 - length(VERTEX) / 90.0, 0.0, 1.0);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(-grad.x, 0.0, -grad.y, 0.0)).xyz * 3.0 * nfade);
	float dampk = damp_amt * smoothstep(-tw * 0.1, -tw * 0.5, lat_c) * edge;
	col *= 1.0 - detail * (0.14 * ruts * rut_depth + 0.28 * prints + 0.18 * dampk);
	col *= mix(1.0, 0.86 + 0.3 * smoothstep(0.25, 0.75, vnoise(p * 2.6)), detail * (1.0 - edge) * (1.0 - paved));
	rough = mix(rough, 0.5, detail * dampk * 0.7);
	AO = 1.0 - detail * 0.5 * clamp(ruts * rut_depth * 0.6 + prints, 0.0, 1.0);
	AO_LIGHT_AFFECT = 0.8;
	// finish line across the home straight, painted fabric / paint worn by hooves
	float fl = (1.0 - smoothstep(0.2, 0.3, abs(p.x - finish_x))) * step(abs(p.y - rad), tw * 0.5);
	float wear = fbm(p * 6.0);
	col = mix(col, vec3(0.95), fl * (0.9 - 0.35 * detail * smoothstep(0.35, 0.7, wear)));
	col *= 1.0 - fl * 0.16 * detail * smoothstep(0.5, 0.8, n2);
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.15;
}
"""

const CROWD_SHADER := """shader_type spatial;
render_mode cull_disabled;
uniform float cheer = 0.4;
varying vec4 v_custom;
void vertex() {
	float ph = INSTANCE_CUSTOM.x * 6.2831;
	float en = INSTANCE_CUSTOM.y;
	float c = clamp(cheer * (0.5 + 0.95 * en), 0.0, 1.5);
	float beat = sin(TIME * (4.5 + 3.5 * en) + ph);
	float grounded = step(0.02, VERTEX.y);
	VERTEX.y += max(beat, 0.0) * 0.17 * c * grounded;
	float w = UV.y;
	VERTEX.x += w * sin(TIME * (6.0 + 2.5 * en) + ph * 1.3) * 0.13 * (0.25 + c);
	VERTEX.y += w * 0.09 * c * beat;
	VERTEX.x += grounded * sin(TIME * 1.3 + ph) * 0.02 * VERTEX.y;
	v_custom = INSTANCE_CUSTOM;
}
void fragment() {
	float part = UV.x;
	vec3 shirt = COLOR.rgb;
	vec3 skin = mix(vec3(0.94, 0.75, 0.6), vec3(0.4, 0.26, 0.17), v_custom.z);
	vec3 hair = mix(vec3(0.07, 0.05, 0.04), vec3(0.62, 0.46, 0.22), v_custom.w);
	vec3 pants = mix(vec3(0.12, 0.14, 0.22), shirt * 0.35, 0.35);
	vec3 c = part < 0.12 ? pants : (part < 0.37 ? shirt : (part < 0.62 ? skin : hair));
	if (part > 0.2 && part < 0.3 && UV.y > 0.82) { c = skin; }
	ALBEDO = c;
	ROUGHNESS = 0.85;
}
"""

const RIBBON_SHADER := """shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec3 col_a : source_color = vec3(0.1, 0.9, 1.0);
uniform vec3 col_b : source_color = vec3(1.0, 0.1, 0.8);
uniform float speed = 0.5;
uniform float cells = 3.0;
uniform float energy = 1.5;
float hash(float n) { return fract(sin(n) * 43758.5453); }
void fragment() {
	float x = UV.x * cells + TIME * speed;
	float cell = floor(x);
	float fx = fract(x);
	float block = floor(cell / 9.0);
	vec3 base = mix(col_a, col_b, step(0.5, hash(block * 7.3)));
	float row = floor(UV.y * 5.0);
	float glyph = step(0.38, hash(cell * 3.1 + row * 17.0)) * step(0.12, fx) * step(fx, 0.88) * step(0.16, UV.y) * step(UV.y, 0.84);
	float gap = step(1.0, mod(cell, 9.0));
	float led = 0.72 + 0.28 * step(0.5, fract(UV.y * 20.0));
	ALBEDO = base * (0.1 + 0.9 * glyph * gap) * led * energy;
}
"""

const WATER_SHADER := """shader_type spatial;
render_mode cull_disabled;
uniform vec3 deep : source_color = vec3(0.05, 0.2, 0.3);
uniform vec3 shallow : source_color = vec3(0.2, 0.5, 0.58);
uniform float rim_power = 3.0;
uniform float rim_strength = 0.0;
uniform float alpha = 1.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	vec2 p = UV * 60.0;
	float n = vnoise(p * 0.6 + vec2(TIME * 0.35, TIME * 0.2)) + 0.5 * vnoise(p * 1.7 - vec2(TIME * 0.5, 0.0));
	float glint = smoothstep(1.12, 1.3, n);
	ALBEDO = mix(deep, shallow, n * 0.55) + vec3(glint) * 0.5;
	ROUGHNESS = 0.08;
	METALLIC = 0.6;
	NORMAL_MAP = vec3(0.5 + 0.08 * sin(n * 9.0), 0.5 + 0.08 * cos(n * 7.0), 1.0);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	EMISSION = vec3(0.55, 0.8, 0.95) * fres * rim_strength;
	ALPHA = alpha;
}
"""

const SCREEN_SHADER := """shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec3 tint : source_color = vec3(0.05, 0.32, 0.55);
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	vec2 g = fract(lp.xy * 4.0) - 0.5;
	float led = smoothstep(0.42, 0.18, length(g));
	float row = step(0.5, fract(lp.y * 0.435 + 0.2));
	float sweep = 0.5 + 0.5 * sin(lp.y * 0.9 - TIME * 1.3 + lp.x * 0.05);
	ALBEDO = tint * led * (0.09 + 0.05 * row + 0.1 * sweep * sweep);
}
"""
const HOLO_SHADER := """shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;
uniform vec3 col_a : source_color = vec3(0.1, 0.9, 1.0);
uniform vec3 col_b : source_color = vec3(1.0, 0.1, 0.8);
uniform float strength = 0.35;
void fragment() {
	vec2 g = floor(vec2(UV.x * 28.0 + TIME * 1.2, UV.y * 7.0));
	float check = mod(g.x + g.y, 2.0);
	float scan = 0.7 + 0.3 * sin(UV.y * 90.0 - TIME * 6.0);
	vec3 c = mix(col_a, col_b, UV.x);
	float fade = smoothstep(0.0, 0.15, UV.y) * smoothstep(1.0, 0.7, UV.y);
	ALBEDO = c * (0.25 + 0.75 * check) * scan;
	ALPHA = strength * fade * (0.35 + 0.65 * check);
}
"""

const FLAG_SHADER := """shader_type spatial;
render_mode cull_disabled;
uniform vec3 col_a : source_color = vec3(0.1, 0.9, 1.0);
uniform vec3 col_b : source_color = vec3(1.0, 0.1, 0.8);
uniform float sss_boost = 0.0;
uniform float rim_strength = 0.0;
uniform float weave = 0.0;
void vertex() {
	float k = UV.x;
	VERTEX.z += sin(TIME * 5.0 + UV.x * 7.0 + INSTANCE_ID_F()) * 0.22 * k;
	VERTEX.y += cos(TIME * 3.7 + UV.x * 5.0) * 0.06 * k;
}
void fragment() {
	ALBEDO = mix(col_a, col_b, step(0.5, fract(UV.y * 2.0 + UV.x * 0.6)));
	ROUGHNESS = 0.7 + weave * 0.12 * sin(UV.x * 240.0) * sin(UV.y * 180.0);
	// backlit cloth: light glows through it, plus a soft fresnel rim
	BACKLIGHT = ALBEDO * sss_boost;
	RIM = rim_strength;
	RIM_TINT = 0.5;
}
"""

# ---- track numbers (filled by _setup_track) ----
var _hl: float = 75.0
var _gate_x: float = 0.0
var _len_first: float = 0.0
var _lap_len: float = 0.0
var _finish_x: float = 0.0
var _finish_s: float = 0.0
var _exit_x: float = 0.0
var _stand_z: float = 0.0
var _stand_x0: float = 0.0
var _stand_x1: float = 0.0
# ---- race state ----
var _phase: int = Phase.INTRO
var _phase_t: float = 0.0
var _race_t: float = 0.0
var _tw: float = 0.0
var _horses: Array[Dictionary] = []
var _player_horse: Dictionary = {}
var _kicks: PackedFloat32Array = PackedFloat32Array()
var _qte_times: PackedFloat32Array = PackedFloat32Array()
var _music: AudioStreamPlayer
# ---- photo finish ----
var _photos: Dictionary = {}
var _photo_tags: Dictionary = {}
var _photo_t: float = 0.0
var _photo_over: bool = false
var _photo_open: bool = false
var _photo_want_collage: bool = false
var _photo_overlay: Control
var _flash_rect: ColorRect
var _music_t: float = 0.0
var _qte_index: int = 0
var _qte_active: bool = false
var _qte_key: String = ""
var _qte_left: float = 0.0
var _hits: int = 0
var _misses: int = 0
var _finish_count: int = 0
var _final_place: int = 0
var _payout: int = 0
var _live_pos: int = 1
var _mounted: bool = false
var _done_wait: float = 0.0
var _cheer: float = 0.4
var _cheer_spike: float = 0.0
var _kick_punch: float = 0.0
var _count_shown: int = -1
var _tote_timer: float = 0.0
# ---- nodes ----
var _race_cam: Camera3D
var _cam_blend: float = -1.0
var _crowd_mat: ShaderMaterial
var _gate_hinges: Array[Node3D] = []
var _gate_lamps: Array[MeshInstance3D] = []
var _gate_lamp_go: StandardMaterial3D
var _tote_label: Label3D
var _qte_root: Control
var _qte_cap: Panel
var _qte_style: StyleBoxFlat
var _qte_letter: Label
var _qte_bar: ColorRect
var _qte_title: Label
var _qte_note: Label
var _big_label: Label
var _sub_label: Label
var _snd_crowd: AudioStreamPlayer
var _snd_hooves: AudioStreamPlayer  ## distant field of horses (looping)
var _hoof_singles: Array[AudioStreamWAV] = []
var _hoof_doubles: Array[AudioStreamWAV] = []
var _hoof_pool: Array[AudioStreamPlayer] = []
var _hoof_pool_i: int = 0
var _hoof_last_phase: float = -1.0
var _snd_gate: AudioStreamPlayer
var _snd_kick: AudioStreamPlayer
var _snd_miss: AudioStreamPlayer
var _snd_prompt: AudioStreamPlayer
var _snd_bell: AudioStreamPlayer
var _snd_fanfare: AudioStreamPlayer
var _snd_shutter: AudioStreamPlayer
var _noise_tex: NoiseTexture2D
var _kit = null  ## DetailKit (surface_detail_kit.gd)

# ================================================================ theme / track maths

func _init_theme() -> void:
	_kit = DetailKit.new()
	_kit.configure_from(self)
	car_title = "TECHNO DERBY"
	if car_display_name == "":
		car_display_name = "TECHNO DERBY"
	sky_top = sky_top_color
	sky_horizon = sky_horizon_color
	fog_color = Color(0.72, 0.79, 0.88)
	fog_density = haze_density
	light_color = sun_color
	light_energy = sun_energy
	ambient_energy = 0.9
	has_ceiling = false
	_setup_track()
	player_start = (_track_point(0.0, _gate_lat(player_gate - 1))[0] as Vector3) + Vector3(0.0, 0.05, 0.0)

func _setup_track() -> void:
	horse_count = clampi(horse_count, 2, 12)
	player_gate = clampi(player_gate, 1, horse_count)
	_hl = straight_length * 0.5
	_gate_x = -_hl - chute_length + gate_setback
	_len_first = _hl - _gate_x
	_lap_len = straight_length * 2.0 + TAU * turn_radius
	_finish_x = _hl - finish_before_turn
	_finish_s = _len_first + _lap_len - finish_before_turn
	_exit_x = _hl - exit_before_turn
	_stand_z = turn_radius + track_width * 0.5 + apron_depth
	_stand_x0 = -_hl + 6.0
	_stand_x1 = _hl - 6.0

## Position and travel direction at distance s along the race path, `lat` metres out from the track centre line.
## The path: gate -> chute -> home straight -> turn 1 -> back straight -> turn 2 -> home straight (laps on).
func _track_point(s: float, lat: float) -> Array:
	var r := turn_radius
	if s < _len_first:
		return [Vector3(_gate_x + s, 0.0, r + lat), Vector3(1.0, 0.0, 0.0)]
	var q := fposmod(s - _len_first, _lap_len)
	var arc := PI * r
	if q < arc:
		var a := q / r
		return [Vector3(_hl + (r + lat) * sin(a), 0.0, (r + lat) * cos(a)), Vector3(cos(a), 0.0, -sin(a))]
	q -= arc
	if q < straight_length:
		return [Vector3(_hl - q, 0.0, -(r + lat)), Vector3(-1.0, 0.0, 0.0)]
	q -= straight_length
	if q < arc:
		var a2 := q / r
		return [Vector3(-_hl - (r + lat) * sin(a2), 0.0, -(r + lat) * cos(a2)), Vector3(-cos(a2), 0.0, sin(a2))]
	q -= arc
	return [Vector3(-_hl + q, 0.0, r + lat), Vector3(1.0, 0.0, 0.0)]

func _in_turn(s: float) -> bool:
	if s < _len_first:
		return false
	var q := fposmod(s - _len_first, _lap_len)
	var arc := PI * turn_radius
	return q < arc or (q > arc + straight_length and q < arc * 2.0 + straight_length)

func _gate_lat(gate_index: int) -> float:
	return (float(gate_index) - float(horse_count - 1) * 0.5) * lane_spacing_gate

func _race_lat(gate_index: int) -> float:
	return (float(gate_index) - float(horse_count - 1) * 0.5) * lane_spacing_race + race_lane_shift

# ================================================================ small builders

func _paint(col: Color, rough: float = 0.6, metal: float = 0.0, two_sided: bool = false, preset: String = "") -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if two_sided:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if preset != "" and _kit != null:
		_kit.apply_pbr_detail(m, preset)
	return m

func _lit(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy * (_kit.emission_scale() if _kit != null else 1.0)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

## Weathered concrete / painted steel: a noise layer in world space so big surfaces never look flat.
func _textured(col: Color, rough: float, scale: float = 0.07, metal: float = 0.0, preset: String = "") -> StandardMaterial3D:
	if _noise_tex == null:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.frequency = 0.02
		n.fractal_octaves = 5
		var g := Gradient.new()
		g.set_color(0, Color(0.72, 0.72, 0.72))
		g.set_color(1, Color(1.0, 1.0, 1.0))
		_noise_tex = NoiseTexture2D.new()
		_noise_tex.width = 512
		_noise_tex.height = 512
		_noise_tex.seamless = true
		_noise_tex.noise = n
		_noise_tex.color_ramp = g
	var m := _paint(col, rough, metal, true)
	m.albedo_texture = _noise_tex
	m.roughness_texture = _noise_tex
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(scale, scale, scale)
	if preset != "" and _kit != null:
		_kit.apply_pbr_detail(m, preset)
	return m

func _shader_mat(code: String, params: Dictionary = {}) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = code
	var m := ShaderMaterial.new()
	m.shader = sh
	for k: String in params.keys():
		m.set_shader_parameter(k, params[k])
	if _kit != null and _kit.active():
		var es: float = _kit.emission_scale()
		if code == RIBBON_SHADER and not params.has("energy"):
			m.set_shader_parameter("energy", 1.5 * es)
		elif code == SCREEN_SHADER and not params.has("tint"):
			m.set_shader_parameter("tint", Color(0.05, 0.32, 0.55) * es)
	return m

func _mesh(parent: Node, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO, shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _group(parent: Node, node_name: String, pos: Vector3 = Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.name = node_name
	n.position = pos
	parent.add_child(n)
	return n

## Round tube between two points (structural steel, masts, poles).
func _tube(parent: Node, a: Vector3, b: Vector3, r: float, mat: Material, sides: int = 10, r_end: float = -1.0) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.bottom_radius = r
	c.top_radius = r if r_end < 0.0 else r_end
	c.height = a.distance_to(b)
	c.radial_segments = sides
	c.rings = 1
	var mi := _mesh(parent, c, mat, (a + b) * 0.5)
	var y := (b - a).normalized()
	var x := y.cross(Vector3.FORWARD)
	if x.length() < 0.01:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	mi.basis = Basis(x, y, x.cross(y))
	return mi

func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(d)

## Extrudes a closed profile (x = sideways toward `side_sign` right of travel, y = height) along a ground polyline.
func _extrude_along(points: PackedVector3Array, closed: bool, profile: PackedVector2Array, side_sign: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := points.size()
	var rings: Array[PackedVector3Array] = []
	for i in n:
		var prev: Vector3 = points[(i - 1 + n) % n] if (closed or i > 0) else points[i]
		var next: Vector3 = points[(i + 1) % n] if (closed or i < n - 1) else points[i]
		var dir := next - prev
		dir.y = 0.0
		dir = dir.normalized()
		var right := dir.cross(Vector3.UP) * side_sign
		var ring := PackedVector3Array()
		for pp: Vector2 in profile:
			ring.append(points[i] + right * pp.x + Vector3.UP * pp.y)
		rings.append(ring)
	var count := n if closed else n - 1
	var pc := profile.size()
	for i2 in count:
		var ra: PackedVector3Array = rings[i2]
		var rb: PackedVector3Array = rings[(i2 + 1) % n]
		for j in pc:
			var j2 := (j + 1) % pc
			_quad(st, ra[j], rb[j], rb[j2], ra[j2])
	st.generate_normals()
	return st.commit()

## Extrudes a convex profile given in (z, y) straight along X from x0 to x1, with end caps.
func _extrude_x(profile: PackedVector2Array, x0: float, x1: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pc := profile.size()
	for j in pc:
		var a: Vector2 = profile[j]
		var b: Vector2 = profile[(j + 1) % pc]
		_quad(st, Vector3(x0, a.y, a.x), Vector3(x1, a.y, a.x), Vector3(x1, b.y, b.x), Vector3(x0, b.y, b.x))
	for j2 in range(1, pc - 1):
		for x: float in [x0, x1]:
			st.add_vertex(Vector3(x, profile[0].y, profile[0].x))
			st.add_vertex(Vector3(x, profile[j2].y, profile[j2].x))
			st.add_vertex(Vector3(x, profile[j2 + 1].y, profile[j2 + 1].x))
	st.generate_normals()
	return st.commit()

## Upright LED / glass band along a ground polyline, with UVs running along its length.
func _ribbon_mesh(points: PackedVector3Array, y0: float, y1: float, metres_per_uv: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dist := 0.0
	for i in points.size() - 1:
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		var d2 := dist + a.distance_to(b)
		var u0 := dist / metres_per_uv
		var u1 := d2 / metres_per_uv
		var nrm := (b - a).cross(Vector3.UP).normalized()
		st.set_normal(nrm)
		for v: Array in [[a, y0, u0, 1.0], [b, y0, u1, 1.0], [b, y1, u1, 0.0], [a, y0, u0, 1.0], [b, y1, u1, 0.0], [a, y1, u0, 0.0]]:
			st.set_uv(Vector2(float(v[2]), float(v[3])))
			st.add_vertex((v[0] as Vector3) + Vector3(0.0, float(v[1]), 0.0))
		dist = d2
	return st.commit()

## Folds every mesh under `root` into one mesh per material (labels and anything under `skip` are left alone),
## so a structure made of hundreds of beams costs a handful of draw calls.
func _merge_static(root: Node3D, skip: Array = []) -> void:
	var groups: Dictionary = {}
	var holders: Array[Node] = []
	var stack: Array[Node] = []
	for c in root.get_children():
		stack.append(c)
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if skip.has(n) or not (n is Node3D) or n is Label3D or n is CPUParticles3D or n is MultiMeshInstance3D:
			continue
		for c2 in n.get_children():
			stack.append(c2)
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh == null or mi.material_override == null or mi.material_override is ShaderMaterial:
				continue
			var key := str(mi.material_override.get_instance_id())
			if not groups.has(key):
				groups[key] = []
			(groups[key] as Array).append(mi)
		else:
			holders.append(n)
	var inv := root.global_transform.affine_inverse()
	for key2: String in groups.keys():
		var list: Array = groups[key2]
		if list.size() < 2:
			continue
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		var idx := PackedInt32Array()
		var first: MeshInstance3D = list[0]
		for mi2: MeshInstance3D in list:
			var xf: Transform3D = inv * mi2.global_transform
			var nb: Basis = xf.basis.inverse().transposed()
			for s in mi2.mesh.get_surface_count():
				var arr: Array = mi2.mesh.surface_get_arrays(s)
				var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var nn: Variant = arr[Mesh.ARRAY_NORMAL]
				var ii: Variant = arr[Mesh.ARRAY_INDEX]
				var base := verts.size()
				for k in v.size():
					verts.append(xf * v[k])
					norms.append((nb * (nn as PackedVector3Array)[k]).normalized() if nn != null else Vector3.UP)
				if ii != null and (ii as PackedInt32Array).size() > 0:
					for k2: int in (ii as PackedInt32Array):
						idx.append(base + k2)
				else:
					for k3 in v.size():
						idx.append(base + k3)
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_INDEX] = idx
		var merged := ArrayMesh.new()
		merged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var out := MeshInstance3D.new()
		out.mesh = merged
		out.material_override = first.material_override
		root.add_child(out)
		for mi3: MeshInstance3D in list:
			mi3.get_parent().remove_child(mi3)
			mi3.free()
	holders.reverse()
	for hnode: Node in holders:
		if hnode.get_child_count() == 0 and not hnode.has_meta("keep"):
			hnode.get_parent().remove_child(hnode)
			hnode.free()

func _label(parent: Node, text: String, pos: Vector3, yaw: float, col: Color, font_px: int, pixel: float) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = font_px
	l.pixel_size = pixel
	l.modulate = col
	l.outline_size = int(float(font_px) * 0.12)
	l.outline_modulate = Color(col.r * 0.15, col.g * 0.15, col.b * 0.15, 1.0)
	if project_font != null:
		l.font = project_font
	l.position = pos
	l.rotation.y = yaw
	parent.add_child(l)
	return l

# ================================================================ world

func _build_world() -> void:
	_tune_sky_and_sun()
	_mk_ground()
	_mk_rails()
	_mk_grandstand()
	_mk_crowd()
	_mk_infield()
	_mk_gate()
	_mk_finish_arch()
	_mk_surroundings()
	_mk_bounds()
	_mk_horses()
	_mk_audio()

## 1.0 at the high tier, 0.5 at low, 0 when the detail pass is off (feeds the ground shader).
func _detail_amount() -> float:
	if _kit == null or not _kit.active():
		return 0.0
	return 1.0 if detail_quality_tier >= 2 else 0.5

## Backlight strength for the roof flags (subsurface-style glow through cloth).
func _flag_sss() -> float:
	if _kit == null or not _kit.active() or not sss_enabled:
		return 0.0
	return sss_strength + sss_transmittance_boost

## Pond water: fresnel rim, and see-through enough that the caustics on the bed show.
func _water_mat() -> ShaderMaterial:
	var on: bool = _kit != null and _kit.active()
	var see_through: bool = on and caustics_enabled and detail_quality_tier >= 2
	return _shader_mat(WATER_SHADER, {"rim_power": rim_power, "rim_strength": rim_strength * 0.6 if (on and rim_enabled) else 0.0, "alpha": 0.86 if see_through else 1.0})

func _tune_sky_and_sun() -> void:
	var kit_env: Environment = null
	var kit_sun: DirectionalLight3D = null
	for c in get_children():
		if c is WorldEnvironment:
			var env: Environment = (c as WorldEnvironment).environment
			env.glow_intensity = 0.9
			env.glow_bloom = 0.12
			env.glow_hdr_threshold = 1.1
			env.fog_sky_affect = 0.2
			env.fog_aerial_perspective = 0.3
			kit_env = env
			var sm := env.sky.sky_material as ProceduralSkyMaterial
			if sm != null:
				sm.ground_horizon_color = Color(0.6, 0.67, 0.66)
				sm.ground_bottom_color = Color(0.2, 0.26, 0.18)
				sm.sky_curve = 0.12
		elif c is DirectionalLight3D:
			var sun := c as DirectionalLight3D
			sun.rotation_degrees = Vector3(-sun_height_deg, sun_yaw_deg, 0.0)
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			sun.directional_shadow_max_distance = 160.0
			sun.shadow_blur = 1.3
			sun.light_angular_distance = 0.7
			kit_sun = sun
	if _kit != null:
		_kit.tune_environment(kit_env, kit_sun)

func _mk_ground() -> void:
	var w := straight_length + chute_length + turn_radius * 2.0 + ground_margin * 2.0
	var d := turn_radius * 2.0 + track_width + ground_margin * 2.0
	var cx := (-_hl - chute_length + _hl + turn_radius) * 0.5
	var mat := _shader_mat(GROUND_SHADER, {"hl": _hl, "rad": turn_radius, "tw": track_width, "chute": chute_length, "finish_x": _finish_x, "turf_w": turf_course_width, "pave_far": _stand_z + 46.0, "detail": _detail_amount(), "rut_depth": track_rut_depth})
	var pm := PlaneMesh.new()
	pm.size = Vector2(w, d)
	_mesh(world_root, pm, mat, Vector3(cx, 0.0, 0.0), false)
	var sb := StaticBody3D.new()
	sb.name = "GroundBody"
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(w, 2.0, d)
	cs.shape = bx
	sb.add_child(cs)
	sb.position = Vector3(cx, -1.0, 0.0)
	world_root.add_child(sb)

# ---- rails ----

func _mk_rails() -> void:
	var half := track_width * 0.5
	var r := turn_radius
	# inner rail: one closed loop round the infield (track on the right of travel)
	var inner := PackedVector3Array()
	var q := 0.0
	while q < _lap_len:
		inner.append(_track_point(_len_first + q, -half)[0])
		q += 2.0
	_mk_rail_run(inner, true, 1.0, Color(0.1, 0.9, 1.0))
	# outer rail: one open run from the EXIT gap round the oval, down the chute's inner side, across its back
	# end and up its outer side back to the gap (track on the left of travel all the way)
	var outer := PackedVector3Array()
	var q_exit := _lap_len - straight_length + (_exit_x + _hl)
	q = q_exit + exit_gap_width * 0.5
	while q < _lap_len:
		outer.append(_track_point(_len_first + q, half)[0])
		q += 2.0
	var q_join := PI * r + straight_length + acos(clampf(-(r - half) / (r + half), -1.0, 1.0)) * r
	q = 0.0
	while q < q_join:
		outer.append(_track_point(_len_first + q, half)[0])
		q += 2.0
	var join: Vector3 = _track_point(_len_first + q_join, half)[0]
	outer.append(join)
	var x := join.x - 3.0
	var x_end := -_hl - chute_length
	while x > x_end:
		outer.append(Vector3(x, 0.0, r - half))
		x -= 3.0
	outer.append(Vector3(x_end, 0.0, r - half))
	outer.append(Vector3(x_end, 0.0, r))
	outer.append(Vector3(x_end, 0.0, r + half))
	x = x_end + 3.0
	var x_stop := _exit_x - exit_gap_width * 0.5
	while x < x_stop:
		outer.append(Vector3(x, 0.0, r + half))
		x += 3.0
	outer.append(Vector3(x_stop, 0.0, r + half))
	_mk_rail_run(outer, false, -1.0, Color(1.0, 0.1, 0.8))

func _mk_rail_run(points: PackedVector3Array, closed: bool, side_sign: float, led: Color) -> void:
	var white := _paint(Color(0.94, 0.94, 0.91), 0.35, 0.1, true, "rail_wood")
	white.clearcoat_enabled = true
	white.clearcoat = 0.4
	# top rail, held out over the track on goosenecks, with an LED strip underneath
	var prof := PackedVector2Array()
	for i in 8:
		var a := TAU * float(i) / 8.0
		prof.append(Vector2(0.34 + 0.08 * cos(a), 1.14 + 0.05 * sin(a)))
	_mesh(world_root, _extrude_along(points, closed, prof, side_sign), white)
	var strip := PackedVector2Array([Vector2(0.3, 1.062), Vector2(0.38, 1.062), Vector2(0.38, 1.085), Vector2(0.3, 1.085)])
	var led_mat := _lit(led, 2.2)
	led_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mesh(world_root, _extrude_along(points, closed, strip, side_sign), led_mat, Vector3.ZERO, false)
	# gooseneck posts
	var post: ArrayMesh = HorseModel.loft([[Vector3(0.0, 0.0, 0.0), 0.05, 0.05], [Vector3(0.0, 0.62, 0.0), 0.042, 0.042], [Vector3(0.05, 0.92, 0.0), 0.038, 0.038], [Vector3(0.2, 1.08, 0.0), 0.034, 0.034], [Vector3(0.34, 1.11, 0.0), 0.03, 0.03]], 7, {"up": Vector3.FORWARD, "cap": true})
	var xforms: Array[Transform3D] = []
	var carry := 0.0
	var n := points.size()
	var segs := n if closed else n - 1
	for i2 in segs:
		var a2: Vector3 = points[i2]
		var b2: Vector3 = points[(i2 + 1) % n]
		var seg_len := a2.distance_to(b2)
		if seg_len < 0.001:
			continue
		var dir := (b2 - a2) / seg_len
		var toward := dir.cross(Vector3.UP) * side_sign
		var at := carry
		while at < seg_len:
			xforms.append(Transform3D(Basis(toward, Vector3.UP, toward.cross(Vector3.UP)), a2 + dir * at))
			at += rail_post_spacing
		carry = at - seg_len
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = post
	mm.instance_count = xforms.size()
	for i3 in xforms.size():
		mm.set_instance_transform(i3, xforms[i3])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = white
	world_root.add_child(mmi)

# ---- grandstand ----

func _tier_mesh(x0: float, x1: float, z0: float, y0: float, rows: int, tread: float, riser: float, floating: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var zb := z0 + float(rows) * tread
	var slope := riser / tread * 0.85
	for k in rows:
		var za := z0 + float(k) * tread
		var zc := za + tread
		var y := y0 + float(k) * riser
		var bot_a := (y0 - 1.3 + (za - z0) * slope) if floating else 0.0
		var bot_c := (y0 - 1.3 + (zc - z0) * slope) if floating else 0.0
		var y_prev := (y - riser) if k > 0 else bot_a
		_quad(st, Vector3(x0, y_prev, za), Vector3(x1, y_prev, za), Vector3(x1, y, za), Vector3(x0, y, za))
		_quad(st, Vector3(x0, y, za), Vector3(x1, y, za), Vector3(x1, y, zc), Vector3(x0, y, zc))
		for x: float in [x0, x1]:
			_quad(st, Vector3(x, bot_a, za), Vector3(x, y, za), Vector3(x, y, zc), Vector3(x, bot_c, zc))
	var y_top := y0 + float(rows - 1) * riser
	var bot_b := (y0 - 1.3 + (zb - z0) * slope) if floating else 0.0
	_quad(st, Vector3(x0, bot_b, zb), Vector3(x1, bot_b, zb), Vector3(x1, y_top + 1.1, zb), Vector3(x0, y_top + 1.1, zb))
	if floating:
		_quad(st, Vector3(x0, y0 - 1.3, z0), Vector3(x1, y0 - 1.3, z0), Vector3(x1, bot_b, zb), Vector3(x0, bot_b, zb))
	st.generate_normals()
	return st.commit()

func _seat_backs(parent: Node, x0: float, x1: float, z0: float, y0: float, rows: int, tread: float, riser: float, col: Color) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in rows:
		var z := z0 + float(k) * tread + tread * 0.84
		var y := y0 + float(k) * riser
		_quad(st, Vector3(x0, y, z), Vector3(x1, y, z), Vector3(x1, y + 0.5, z), Vector3(x0, y + 0.5, z))
		_quad(st, Vector3(x0, y + 0.5, z), Vector3(x1, y + 0.5, z), Vector3(x1, y + 0.5, z + 0.07), Vector3(x0, y + 0.5, z + 0.07))
		_quad(st, Vector3(x0, y + 0.24, z - 0.36), Vector3(x1, y + 0.24, z - 0.36), Vector3(x1, y + 0.24, z), Vector3(x0, y + 0.24, z))
	st.generate_normals()
	_mesh(parent, st.commit(), _paint(col, 0.55, 0.0, true, "banner_fabric"), Vector3.ZERO, false)

func _mk_grandstand() -> void:
	var gs := _group(world_root, "Grandstand")
	var x0 := _stand_x0
	var x1 := _stand_x1
	var zf := _stand_z
	var conc := _textured(Color(0.7, 0.69, 0.66), 0.85, 0.07, 0.0, "grandstand_concrete")
	var steel := _textured(Color(0.86, 0.87, 0.9), 0.4, 0.2, 0.5, "rail_painted_metal")
	var dark := _paint(Color(0.1, 0.11, 0.14), 0.45, 0.6, true, "rail_painted_metal")
	var tread := 0.9
	# lower tier, straight off the apron
	var lr := 0.46
	var ly := 2.4
	_mesh(gs, _tier_mesh(x0, x1, zf, ly, stand_lower_rows, tread, lr, false), conc)
	_seat_backs(gs, x0, x1, zf, ly, stand_lower_rows, tread, lr, Color(0.06, 0.32, 0.4))
	var lower_back := zf + float(stand_lower_rows) * tread
	var lower_top := ly + float(stand_lower_rows - 1) * lr
	# glass suite level behind it
	var glass := _paint(Color(0.1, 0.17, 0.24), 0.06, 0.9, true)
	glass.emission_enabled = true
	glass.emission = Color(1.0, 0.8, 0.5)
	glass.emission_energy_multiplier = 0.18
	var suite_z := lower_back + 0.4
	_mesh(gs, _ribbon_mesh(PackedVector3Array([Vector3(x0, 0.0, suite_z), Vector3(x1, 0.0, suite_z)]), lower_top + 1.4, lower_top + 4.2, 6.0), glass)
	_mesh(gs, _extrude_x(PackedVector2Array([Vector2(suite_z - 0.5, lower_top + 4.2), Vector2(suite_z + 3.0, lower_top + 4.2), Vector2(suite_z + 3.0, lower_top + 4.75), Vector2(suite_z - 0.5, lower_top + 4.75)]), x0, x1), steel)
	var mull := x0
	while mull <= x1 + 0.01:
		_tube(gs, Vector3(mull, lower_top + 1.1, suite_z - 0.05), Vector3(mull, lower_top + 4.2, suite_z - 0.05), 0.07, dark, 6)
		mull += 4.6
	# upper deck, hung out over the back of the lower tier
	var ur := 0.56
	var uz := zf + 7.0
	var uy := lower_top + 5.0
	_mesh(gs, _tier_mesh(x0, x1, uz, uy, stand_upper_rows, tread, ur, true), conc)
	_seat_backs(gs, x0, x1, uz, uy, stand_upper_rows, tread, ur, Color(0.45, 0.08, 0.4))
	var upper_back := uz + float(stand_upper_rows) * tread
	var upper_top := uy + float(stand_upper_rows - 1) * ur
	# building mass behind the decks
	var roof_back := upper_back + 3.6
	var roof_y := upper_top + 6.0
	_mesh(gs, _extrude_x(PackedVector2Array([Vector2(upper_back, 0.0), Vector2(roof_back, 0.0), Vector2(roof_back, roof_y + 1.0), Vector2(upper_back, upper_top + 1.1)]), x0 - 1.0, x1 + 1.0), conc)
	# LED ribbons on the front wall and on the upper deck fascia
	var ribbon := _shader_mat(RIBBON_SHADER)
	_mesh(gs, _ribbon_mesh(PackedVector3Array([Vector3(x0, 0.0, zf - 0.06), Vector3(x1, 0.0, zf - 0.06)]), 1.0, 2.25, 10.0), ribbon, Vector3.ZERO, false)
	_mesh(gs, _ribbon_mesh(PackedVector3Array([Vector3(x0, 0.0, uz - 0.06), Vector3(x1, 0.0, uz - 0.06)]), uy - 1.2, uy - 0.1, 10.0), _shader_mat(RIBBON_SHADER, {"speed": -0.4, "col_a": Color(1.0, 0.8, 0.2), "col_b": Color(0.1, 0.9, 1.0)}), Vector3.ZERO, false)
	# front guard rails of both decks
	for rail: Array in [[zf + 0.1, ly], [uz + 0.1, uy]]:
		_tube(gs, Vector3(x0, float(rail[1]) + 1.0, float(rail[0])), Vector3(x1, float(rail[1]) + 1.0, float(rail[0])), 0.04, steel, 6)
		_tube(gs, Vector3(x0, float(rail[1]) + 0.55, float(rail[0])), Vector3(x1, float(rail[1]) + 0.55, float(rail[0])), 0.025, steel, 6)
	# cantilever roof with columns and raking trusses
	var roof_front := zf - 1.6
	var roof_front_y := roof_y - 2.6
	_mesh(gs, _extrude_x(PackedVector2Array([Vector2(roof_front, roof_front_y), Vector2(roof_back + 0.8, roof_y + 1.2), Vector2(roof_back + 0.8, roof_y + 2.3), Vector2(roof_front, roof_front_y + 0.3)]), x0 - 3.0, x1 + 3.0), steel)
	_mesh(gs, _ribbon_mesh(PackedVector3Array([Vector3(x0 - 3.0, 0.0, roof_front - 0.05), Vector3(x1 + 3.0, 0.0, roof_front - 0.05)]), roof_front_y - 0.5, roof_front_y + 0.32, 1000.0), _lit(Color(0.1, 0.9, 1.0), 1.6), Vector3.ZERO, false)
	var cx := x0 + 2.0
	while cx <= x1 - 1.9:
		var col_z := upper_back - 0.6
		_tube(gs, Vector3(cx, upper_top, col_z), Vector3(cx, roof_y + 0.9, col_z), 0.28, steel, 10)
		_tube(gs, Vector3(cx, roof_y + 0.7, col_z), Vector3(cx, roof_front_y - 0.1, roof_front + 0.6), 0.16, steel, 8)
		_tube(gs, Vector3(cx, upper_top + 2.2, col_z), Vector3(cx, lerpf(roof_y, roof_front_y, 0.55), lerpf(col_z, roof_front, 0.55)), 0.1, steel, 6)
		_tube(gs, Vector3(cx, 0.0, lower_back + 1.2), Vector3(cx, uy - 0.6, lower_back + 1.2), 0.3, conc, 10)
		cx += 9.0
	# central clubhouse gable carrying the twin spires
	var gz0 := zf + 5.0
	var gz1 := roof_back - 1.0
	var gy := lerpf(roof_front_y + 0.3, roof_y + 2.3, (gz0 - roof_front) / (roof_back + 0.8 - roof_front)) - 0.4
	var cream := _textured(Color(0.93, 0.9, 0.82), 0.7, 0.07, 0.0, "grandstand_concrete")
	var slate := _textured(Color(0.16, 0.24, 0.27), 0.5, 0.3, 0.3, "rail_painted_metal")
	_mesh(gs, _extrude_x(PackedVector2Array([Vector2(gz0, gy), Vector2(gz1, gy), Vector2(gz1, gy + 4.0), Vector2((gz0 + gz1) * 0.5, gy + 7.2), Vector2(gz0, gy + 4.0)]), -15.0, 15.0), cream)
	_mesh(gs, _extrude_x(PackedVector2Array([Vector2(gz0 - 0.6, gy + 3.8), Vector2((gz0 + gz1) * 0.5, gy + 7.6), Vector2(gz1 + 0.6, gy + 3.8), Vector2((gz0 + gz1) * 0.5, gy + 7.1)]), -15.8, 15.8), slate)
	for sx: float in [-1.0, 1.0]:
		var sp := _group(gs, "Spire", Vector3(sx * 21.0, gy, (gz0 + gz1) * 0.5))
		_mesh(sp, HorseModel.loft([[Vector3(0.0, 0.0, 0.0), 3.0, 3.0], [Vector3(0.0, 2.5, 0.0), 3.0, 3.0], [Vector3(0.0, 6.5, 0.0), 2.85, 2.85], [Vector3(0.0, 7.0, 0.0), 3.1, 3.1]], 8, {"up": Vector3.FORWARD, "rows": 6}), cream)
		_mesh(sp, HorseModel.loft([[Vector3(0.0, 6.9, 0.0), 3.5, 3.5], [Vector3(0.0, 7.5, 0.0), 3.3, 3.3], [Vector3(0.0, 9.2, 0.0), 2.0, 2.0], [Vector3(0.0, 13.0, 0.0), 1.05, 1.05], [Vector3(0.0, 18.5, 0.0), 0.32, 0.32], [Vector3(0.0, 21.0, 0.0), 0.05, 0.05]], 8, {"up": Vector3.FORWARD, "cap": true}), slate)
		var ring := TorusMesh.new()
		ring.inner_radius = 3.25
		ring.outer_radius = 3.5
		ring.rings = 24
		ring.ring_segments = 6
		_mesh(sp, ring, _lit(Color(1.0, 0.1, 0.8), 2.4), Vector3(0.0, 7.05, 0.0), false)
		var ball := SphereMesh.new()
		ball.radius = 0.42
		ball.height = 0.84
		_mesh(sp, ball, _paint(Color(1.0, 0.8, 0.3), 0.2, 1.0), Vector3(0.0, 21.2, 0.0))
		_tube(sp, Vector3(0.0, 21.4, 0.0), Vector3(0.0, 24.6, 0.0), 0.06, steel, 6, 0.01)
		for w in 4:
			var ang := PI * 0.25 + PI * 0.5 * float(w)
			_mesh(sp, HorseModel.loft([[Vector3(sin(ang) * 2.96, 3.0, cos(ang) * 2.96), 0.5, 0.9], [Vector3(sin(ang) * 3.02, 3.0, cos(ang) * 3.02), 0.5, 0.9]], 10, {"up": Vector3.UP if absf(cos(ang)) > 0.5 else Vector3.UP, "cap": true, "rows": 1}), glass, Vector3.ZERO, false)
	# stadium name on the gable, facing the track
	var sign := _label(gs, "TECHNO DERBY", Vector3(0.0, gy + 2.3, gz0 - 0.12), PI, Color(0.3, 1.9, 2.3), 200, 0.016)
	sign.double_sided = false
	# stair towers on both ends with glowing bands
	for ex: float in [x0 - 4.5, x1 + 4.5]:
		var tower := _group(gs, "StairTower", Vector3(ex, 0.0, lower_back + 1.0))
		_mesh(tower, HorseModel.loft([[Vector3(0.0, 0.0, 0.0), 3.4, 3.4], [Vector3(0.0, 8.0, 0.0), 3.4, 3.4], [Vector3(0.0, roof_y - 1.0, 0.0), 3.4, 3.4], [Vector3(0.0, roof_y, 0.0), 3.0, 3.0]], 14, {"up": Vector3.FORWARD, "cap": true}), conc)
		for b in 4:
			var band := TorusMesh.new()
			band.inner_radius = 3.36
			band.outer_radius = 3.5
			band.rings = 28
			band.ring_segments = 5
			_mesh(tower, band, _lit(Color(0.1, 0.9, 1.0) if b % 2 == 0 else Color(1.0, 0.1, 0.8), 1.8), Vector3(0.0, 3.5 + float(b) * 4.6, 0.0), false)
	# flags along the roof edge
	var flag_mesh := PlaneMesh.new()
	flag_mesh.size = Vector2(2.6, 1.5)
	flag_mesh.subdivide_width = 8
	flag_mesh.orientation = PlaneMesh.FACE_Z
	var fx := x0
	var fi := 0
	while fx <= x1 + 0.01:
		_tube(gs, Vector3(fx, roof_y + 2.0, roof_back), Vector3(fx, roof_y + 7.5, roof_back), 0.06, steel, 6)
		var fm := _shader_mat(FLAG_SHADER.replace("INSTANCE_ID_F()", "%0.1f" % (float(fi) * 1.7)), {"col_a": Color(0.1, 0.9, 1.0) if fi % 2 == 0 else Color(1.0, 0.85, 0.2), "col_b": Color(1.0, 0.1, 0.8) if fi % 3 != 0 else Color(0.95, 0.95, 0.95), "sss_boost": _flag_sss(), "rim_strength": rim_strength * 0.5 if (_kit != null and _kit.active() and rim_enabled) else 0.0, "weave": _detail_amount()})
		_mesh(gs, flag_mesh, fm, Vector3(fx + 1.35, roof_y + 6.7, roof_back), false)
		fx += 13.4
		fi += 1
	_merge_static(gs)

# ---- crowd ----

func _person_mesh(arms_up: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fwd := Vector3.FORWARD
	_person_part(st, HorseModel.loft([[Vector3(0.0, 0.0, 0.0), 0.13, 0.09], [Vector3(0.0, 0.45, 0.0), 0.15, 0.1], [Vector3(0.0, 0.9, 0.0), 0.17, 0.11]], 6, {"up": fwd, "rows": 2}), 0.0, Vector3.ZERO, 0.0)
	_person_part(st, HorseModel.loft([[Vector3(0.0, 0.88, 0.0), 0.17, 0.11], [Vector3(0.0, 1.2, 0.0), 0.19, 0.115], [Vector3(0.0, 1.42, 0.0), 0.2, 0.1], [Vector3(0.0, 1.5, 0.0), 0.07, 0.06]], 6, {"up": fwd, "rows": 4}), 0.25, Vector3.ZERO, 0.0)
	var head := SphereMesh.new()
	head.radius = 0.105
	head.height = 0.22
	head.radial_segments = 8
	head.rings = 5
	_person_part(st, head, 0.5, Vector3(0.0, 1.63, 0.0), 0.0)
	for s: float in [-1.0, 1.0]:
		var sh := Vector3(s * 0.2, 1.4, 0.0)
		var hand := Vector3(s * 0.36, 1.98, -0.06) if arms_up else Vector3(s * 0.06, 1.22, -0.27)
		var elbow := sh.lerp(hand, 0.5) + (Vector3(s * 0.08, 0.0, -0.05) if arms_up else Vector3(s * 0.12, -0.08, 0.0))
		_person_part(st, HorseModel.loft([[sh, 0.05, 0.05], [elbow, 0.042, 0.042], [hand, 0.038, 0.038]], 5, {"up": fwd if arms_up else Vector3.UP, "rows": 4, "cap": true}), 0.25, sh, sh.distance_to(hand))
	st.generate_normals()
	return st.commit()

## Adds a mesh to the person with UV.x = part id (0 trousers, 0.25 shirt, 0.5 skin, 0.75 hair) and UV.y = arm weight.
func _person_part(st: SurfaceTool, mesh: Mesh, part: float, offset_or_pivot: Vector3, arm_len: float) -> void:
	var arr: Array = mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: Variant = arr[Mesh.ARRAY_INDEX]
	var order := PackedInt32Array()
	if idx != null and (idx as PackedInt32Array).size() > 0:
		order = idx
	else:
		for i in v.size():
			order.append(i)
	for i2: int in order:
		var p: Vector3 = v[i2]
		var w := 0.0
		var pid := part
		if arm_len > 0.0:
			w = clampf(p.distance_to(offset_or_pivot) / arm_len, 0.0, 1.0)
		else:
			p += offset_or_pivot
			if part == 0.5 and (v[i2].y > 0.035 or v[i2].z > 0.03):
				pid = 0.75
		st.set_uv(Vector2(pid, w))
		st.add_vertex(p)

func _mk_crowd() -> void:
	_crowd_mat = _shader_mat(CROWD_SHADER, {"cheer": crowd_base_cheer})
	var rng := RandomNumberGenerator.new()
	rng.seed = 7741
	var spots: Array[Vector3] = []
	var tread := 0.9
	var lower_top := 2.4 + float(stand_lower_rows - 1) * 0.46
	for tier: Array in [[_stand_z, 2.4, stand_lower_rows, 0.46], [_stand_z + 7.0, lower_top + 5.0, stand_upper_rows, 0.56]]:
		for k in int(tier[2]):
			var y: float = float(tier[1]) + float(k) * float(tier[3])
			var z: float = float(tier[0]) + float(k) * tread + 0.36
			var x := _stand_x0 + 0.7
			while x < _stand_x1 - 0.6:
				if fposmod(x - _stand_x0, 14.0) > 1.5 and rng.randf() < crowd_fill:
					spots.append(Vector3(x + rng.randf_range(-0.08, 0.08), y, z + rng.randf_range(-0.06, 0.06)))
				x += crowd_spacing
	# railbirds on the apron, two deep, leaving the EXIT gate clear
	var rz := turn_radius + track_width * 0.5 + 2.4
	var rx := -_hl - 14.0
	while rx < _hl + 6.0:
		if absf(rx - _exit_x) > exit_gap_width * 0.5 + 3.0:
			if rng.randf() < 0.8:
				spots.append(Vector3(rx, 0.0, rz + rng.randf_range(-0.15, 0.15)))
			if rng.randf() < 0.45:
				spots.append(Vector3(rx + 0.3, 0.0, rz + 0.9 + rng.randf_range(-0.2, 0.3)))
		rx += 0.72
	var shirts: Array[Color] = [Color(0.85, 0.15, 0.15), Color(0.15, 0.35, 0.8), Color(0.95, 0.85, 0.25), Color(0.92, 0.92, 0.92), Color(0.1, 0.6, 0.35), Color(0.95, 0.5, 0.1), Color(0.55, 0.2, 0.7), Color(0.1, 0.75, 0.8), Color(0.9, 0.3, 0.6), Color(0.2, 0.2, 0.25)]
	var lists: Array = [[], []]
	for sp: Vector3 in spots:
		(lists[0 if rng.randf() < 0.42 else 1] as Array).append(sp)
	for variant in 2:
		var list: Array = lists[variant]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = _person_mesh(variant == 0)
		mm.instance_count = list.size()
		for i in list.size():
			var sc := rng.randf_range(0.9, 1.07)
			var b := Basis(Vector3.UP, rng.randf_range(-0.3, 0.3)).scaled(Vector3(sc, sc * rng.randf_range(0.93, 1.06), sc))
			mm.set_instance_transform(i, Transform3D(b, list[i] as Vector3))
			var shirt: Color = shirts[rng.randi() % shirts.size()]
			mm.set_instance_color(i, shirt.lerp(Color(rng.randf(), rng.randf(), rng.randf()), 0.25))
			mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Crowd%d" % variant
		mmi.multimesh = mm
		mmi.material_override = _crowd_mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.extra_cull_margin = 1.0
		world_root.add_child(mmi)

# ---- infield: pond, fountains, tote board ----

func _mk_infield() -> void:
	var inf := _group(world_root, "Infield")
	var free_half := turn_radius - track_width * 0.5 - 1.6 - turf_course_width
	# pond with a stone rim
	var pc := Vector3(_hl * 0.3, 0.0, -free_half * 0.3)
	var pond_rx := minf(_hl * 0.55, 42.0)
	var pond_rz := free_half * 0.5
	for layer in 2:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var grow := 1.0 if layer == 1 else 1.06
		var y := 0.05 if layer == 1 else 0.03
		var steps := 56
		for i in steps:
			var a0 := TAU * float(i) / float(steps)
			var a1 := TAU * float(i + 1) / float(steps)
			var w0 := 1.0 + 0.1 * sin(a0 * 3.0 + 0.7) + 0.05 * sin(a0 * 5.0)
			var w1 := 1.0 + 0.1 * sin(a1 * 3.0 + 0.7) + 0.05 * sin(a1 * 5.0)
			var p0 := Vector3(cos(a0) * pond_rx * w0 * grow, y, sin(a0) * pond_rz * w0 * grow)
			var p1 := Vector3(cos(a1) * pond_rx * w1 * grow, y, sin(a1) * pond_rz * w1 * grow)
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(0.5, 0.5))
			st.add_vertex(Vector3(0.0, y, 0.0))
			st.set_uv(Vector2(0.5 + p0.x / (pond_rx * 2.4), 0.5 + p0.z / (pond_rx * 2.4)))
			st.add_vertex(p0)
			st.set_uv(Vector2(0.5 + p1.x / (pond_rx * 2.4), 0.5 + p1.z / (pond_rx * 2.4)))
			st.add_vertex(p1)
		var mat: Material = _water_mat() if layer == 1 else _textured(Color(0.6, 0.58, 0.52), 0.8, 0.3, 0.0, "grandstand_concrete")
		if layer == 0 and _kit != null:
			var cm: Material = _kit.caustics_material()
			if cm != null:
				mat.next_pass = cm
		var pm := _mesh(inf, st.commit(), mat, pc, false)
		if mat is StandardMaterial3D:
			(mat as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
		pm.name = "Pond%d" % layer
	var drop := StandardMaterial3D.new()
	drop.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	drop.vertex_color_use_as_albedo = true
	drop.albedo_color = Color(0.85, 0.95, 1.0, 0.55)
	var drop_fade := Gradient.new()
	drop_fade.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	drop_fade.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var drop_tex := GradientTexture2D.new()
	drop_tex.gradient = drop_fade
	drop_tex.fill = GradientTexture2D.FILL_RADIAL
	drop_tex.fill_from = Vector2(0.5, 0.5)
	drop_tex.fill_to = Vector2(0.5, 0.0)
	drop_tex.width = 32
	drop_tex.height = 32
	drop.albedo_texture = drop_tex
	var dq := QuadMesh.new()
	dq.size = Vector2(0.28, 0.28)
	dq.material = drop
	for f in 3:
		var jet := CPUParticles3D.new()
		jet.amount = 90
		jet.lifetime = 1.7
		jet.mesh = dq
		jet.direction = Vector3.UP
		jet.spread = 7.0
		jet.initial_velocity_min = 8.5 + float(f % 2) * 2.5
		jet.initial_velocity_max = 10.0 + float(f % 2) * 2.5
		jet.gravity = Vector3(0.0, -11.0, 0.0)
		jet.position = pc + Vector3((float(f) - 1.0) * pond_rx * 0.42, 0.1, 0.0)
		jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		inf.add_child(jet)
		var nozzle: ArrayMesh = HorseModel.loft([[Vector3(0.0, 0.0, 0.0), 0.6, 0.6], [Vector3(0.0, 0.25, 0.0), 0.5, 0.5], [Vector3(0.0, 0.5, 0.0), 0.16, 0.16]], 10, {"up": Vector3.FORWARD, "cap": true})
		_mesh(inf, nozzle, _paint(Color(0.3, 0.32, 0.36), 0.4, 0.8), jet.position - Vector3(0.0, 0.08, 0.0))
	# tote board facing the stands
	var tz := free_half - 4.0
	var tote := _group(inf, "ToteBoard", Vector3(-_hl * 0.25, 0.0, tz))
	var frame := _paint(Color(0.08, 0.09, 0.12), 0.4, 0.7, true, "rail_painted_metal")
	var tw := 30.0
	for lx: float in [-tw * 0.36, tw * 0.36]:
		_mesh(tote, HorseModel.loft([[Vector3(lx, 0.0, 0.0), 0.7, 0.5], [Vector3(lx, 2.0, 0.0), 0.5, 0.4], [Vector3(lx, 4.2, 0.0), 0.42, 0.34]], 8, {"up": Vector3.FORWARD, "cap": true}), frame)
	_mesh(tote, _extrude_x(PackedVector2Array([Vector2(-0.5, 4.0), Vector2(0.5, 4.0), Vector2(0.5, 14.2), Vector2(-0.5, 14.2)]), -tw * 0.5, tw * 0.5), frame)
	var screen := _shader_mat(SCREEN_SHADER)
	var ribbon := _shader_mat(RIBBON_SHADER, {"speed": 0.8})
	for face: float in [1.0, -1.0]:
		# LED face, running light band above it and a slim one below, on the stand side and the back-straight side
		_mesh(tote, _ribbon_mesh(PackedVector3Array([Vector3(face * (tw * 0.5 - 0.5), 0.0, face * 0.52), Vector3(-face * (tw * 0.5 - 0.5), 0.0, face * 0.52)]), 4.5, 13.7, 1000.0), screen, Vector3.ZERO, false)
		_mesh(tote, _ribbon_mesh(PackedVector3Array([Vector3(face * tw * 0.5, 0.0, face * 0.54), Vector3(-face * tw * 0.5, 0.0, face * 0.54)]), 14.2, 15.0, 8.0), ribbon, Vector3.ZERO, false)
		_mesh(tote, _ribbon_mesh(PackedVector3Array([Vector3(face * tw * 0.5, 0.0, face * 0.54), Vector3(-face * tw * 0.5, 0.0, face * 0.54)]), 3.7, 4.0, 8.0), ribbon, Vector3.ZERO, false)
	_label(tote, "TECHNO DERBY", Vector3(0.0, 12.2, 0.58), 0.0, Color(0.3, 1.9, 2.3), 150, 0.0135).double_sided = false
	_label(tote, "RACE 7  //  %d RUNNERS  //  DIRT  //  FAST" % horse_count, Vector3(0.0, 10.55, 0.58), 0.0, Color(2.2, 0.4, 1.8), 64, 0.0135).double_sided = false
	_tote_label = _label(tote, "", Vector3(0.0, 7.3, 0.58), 0.0, Color(2.2, 1.9, 0.5), 110, 0.0135)
	_tote_label.line_spacing = -8.0
	_tote_label.double_sided = false
	# the side the riders see down the back straight
	_label(tote, "TECHNO DERBY", Vector3(0.0, 10.6, -0.58), PI, Color(2.2, 0.4, 1.8), 150, 0.021).double_sided = false
	_label(tote, "KICK TO WIN  //  %s" % " ".join(qte_keys), Vector3(0.0, 7.0, -0.58), PI, Color(0.3, 1.9, 2.3), 96, 0.0135).double_sided = false
	# back-stays so the board is a built thing, not a slab
	for bx: float in [-tw * 0.36, 0.0, tw * 0.36]:
		_tube(tote, Vector3(bx, 0.0, -3.4), Vector3(bx, 12.6, -0.5), 0.16, frame, 8)
		_tube(tote, Vector3(bx, 0.0, -3.4), Vector3(bx, 4.2, -0.5), 0.1, frame, 6)
	# winning post on the inner rail at the line
	var post := _group(inf, "WinningPost", Vector3(_finish_x, 0.0, turn_radius - track_width * 0.5 - 1.2))
	_tube(post, Vector3.ZERO, Vector3(0.0, 6.5, 0.0), 0.14, _paint(Color(0.95, 0.95, 0.95), 0.4), 10)
	for b in 5:
		_tube(post, Vector3(0.0, 0.8 + float(b) * 1.2, 0.0), Vector3(0.0, 1.3 + float(b) * 1.2, 0.0), 0.15, _lit(Color(1.0, 0.1, 0.8), 1.6), 10)
	var disc := CylinderMesh.new()
	disc.top_radius = 0.9
	disc.bottom_radius = 0.9
	disc.height = 0.12
	disc.radial_segments = 24
	var dm := _mesh(post, disc, _lit(Color(1.0, 0.15, 0.15), 1.2), Vector3(0.0, 7.2, 0.0))
	dm.rotation.z = PI * 0.5

# ---- starting gate ----

func _mk_gate() -> void:
	var gate := _group(world_root, "StartingGate", Vector3(_gate_x, 0.0, turn_radius))
	var steel := _textured(Color(0.2, 0.42, 0.3), 0.45, 0.6, 0.5, "rail_painted_metal")
	var pad := _paint(Color(0.12, 0.13, 0.15), 0.75)
	_kit.apply_pbr_detail(pad, "kart_rubber_tire", {"uv": 0.7, "bump": 0.6})
	var chrome := _paint(Color(0.85, 0.87, 0.9), 0.2, 1.0)
	var rear := -2.0
	var front := 2.65
	var half := float(horse_count) * 0.5 * lane_spacing_gate
	for i in horse_count + 1:
		var z := -half + float(i) * lane_spacing_gate
		# padded stall divider on a steel spine
		_mesh(gate, HorseModel.loft([[Vector3(rear, 1.15, z), 0.07, 0.85], [Vector3(rear + 0.25, 1.15, z), 0.09, 0.9], [Vector3(front - 0.3, 1.15, z), 0.09, 0.9], [Vector3(front, 1.15, z), 0.06, 0.8]], 10, {"up": Vector3.UP, "cap": true}), pad)
		_tube(gate, Vector3(front, 0.0, z), Vector3(front, 3.0, z), 0.07, steel, 8)
		_tube(gate, Vector3(rear, 0.0, z), Vector3(rear, 3.0, z), 0.07, steel, 8)
		_tube(gate, Vector3(rear, 2.95, z), Vector3(front, 2.95, z), 0.05, steel, 6)
		_tube(gate, Vector3(rear, 0.22, z), Vector3(front, 0.22, z), 0.05, steel, 6)
	# overhead trusses front and rear
	for x: float in [rear, front]:
		_tube(gate, Vector3(x, 3.0, -half - 0.3), Vector3(x, 3.0, half + 0.3), 0.09, steel, 8)
		_tube(gate, Vector3(x, 3.55, -half - 0.3), Vector3(x, 3.55, half + 0.3), 0.07, steel, 8)
		for i2 in horse_count:
			var za := -half + float(i2) * lane_spacing_gate
			_tube(gate, Vector3(x, 3.0, za), Vector3(x, 3.55, za + lane_spacing_gate), 0.035, steel, 5)
	_gate_lamp_go = _lit(Color(0.2, 1.0, 0.3), 3.0)
	var red := _lit(Color(1.0, 0.12, 0.1), 2.6)
	var door_w := (lane_spacing_gate - 0.2) * 0.5
	for g in horse_count:
		var zc := -half + (float(g) + 0.5) * lane_spacing_gate
		# stall numbers (rear for the riders, front for the stands) and the start lamp
		_label(gate, str(g + 1), Vector3(rear - 0.1, 3.28, zc), -PI * 0.5, Color(2.0, 2.0, 2.0), 72, 0.0058).double_sided = false
		_label(gate, str(g + 1), Vector3(front + 0.1, 3.28, zc), PI * 0.5, Color(2.0, 2.0, 2.0), 72, 0.0058).double_sided = false
		var lamp := SphereMesh.new()
		lamp.radius = 0.09
		lamp.height = 0.18
		_gate_lamps.append(_mesh(gate, lamp, red, Vector3(front + 0.06, 3.02, zc - lane_spacing_gate * 0.32), false))
		# front doors: two padded leaves that spring open
		for side: float in [-1.0, 1.0]:
			var hinge := _group(gate, "Door", Vector3(front, 0.0, zc + side * (lane_spacing_gate * 0.5 - 0.1)))
			_mesh(hinge, HorseModel.loft([[Vector3(0.0, 1.35, 0.0), 0.05, 0.62], [Vector3(0.0, 1.35, -side * door_w * 0.5), 0.06, 0.66], [Vector3(0.0, 1.35, -side * door_w), 0.04, 0.6]], 8, {"up": Vector3.UP, "cap": true}), pad)
			_tube(hinge, Vector3(0.05, 0.9, -side * 0.08), Vector3(0.05, 0.9, -side * door_w), 0.02, chrome, 5)
			_tube(hinge, Vector3(0.05, 1.8, -side * 0.08), Vector3(0.05, 1.8, -side * door_w), 0.02, chrome, 5)
			hinge.set_meta("open_yaw", -side * 1.75)
			_gate_hinges.append(hinge)
	# towing wheels and the tractor hitch
	var tyre := TorusMesh.new()
	tyre.inner_radius = 0.3
	tyre.outer_radius = 0.58
	tyre.rings = 20
	tyre.ring_segments = 10
	var rubber := _paint(Color(0.04, 0.04, 0.045), 0.85, 0.0, false, "kart_rubber_tire")
	for wz: float in [-half - 0.75, half + 0.75]:
		for wx: float in [rear + 0.9, front - 0.9]:
			var wheel := _mesh(gate, tyre, rubber, Vector3(wx, 0.58, wz))
			wheel.rotation.x = PI * 0.5
			_tube(gate, Vector3(wx, 0.58, wz - 0.13), Vector3(wx, 0.58, wz + 0.13), 0.24, chrome, 12)
		_tube(gate, Vector3(rear, 1.1, wz), Vector3(front, 1.1, wz), 0.07, steel, 8)
	# one sign per side, each readable only from its own side (a two-sided label reads mirrored from behind)
	_label(gate, "TECHNO DERBY", Vector3(rear - 0.12, 3.95, 0.0), -PI * 0.5, Color(0.3, 1.9, 2.3), 64, 0.0075).double_sided = false
	_label(gate, "TECHNO DERBY", Vector3(front + 0.12, 3.95, 0.0), PI * 0.5, Color(0.3, 1.9, 2.3), 64, 0.0075).double_sided = false
	var live: Array = []
	live.append_array(_gate_hinges)
	live.append_array(_gate_lamps)
	_merge_static(gate, live)
	for hinge2: Node3D in _gate_hinges:
		_merge_static(hinge2)

func _open_gate() -> void:
	_play(_snd_gate, 1.0)
	for hinge: Node3D in _gate_hinges:
		var tw := create_tween()
		tw.tween_property(hinge, "rotation:y", float(hinge.get_meta("open_yaw")), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for lamp: MeshInstance3D in _gate_lamps:
		lamp.material_override = _gate_lamp_go

# ---- finish arch ----

func _mk_finish_arch() -> void:
	var arch := _group(world_root, "FinishArch", Vector3(_finish_x, 0.0, turn_radius))
	var steel := _textured(Color(0.84, 0.86, 0.9), 0.35, 0.5, 0.6, "rail_painted_metal")
	var dark := _paint(Color(0.07, 0.08, 0.11), 0.4, 0.7, false, "rail_painted_metal")
	var za := -track_width * 0.5 - 1.5
	var zb := track_width * 0.5 + 1.5
	var top: Array = []
	var low: Array = []
	var n := 14
	for i in n + 1:
		var t := float(i) / float(n)
		var z := lerpf(za, zb, t)
		var rise := pow(sin(PI * t), 0.75)
		top.append([Vector3(0.0, 3.2 + 7.3 * rise, z), 0.3, 0.3])
		low.append([Vector3(0.0, 2.2 + 6.6 * rise, z), 0.2, 0.2])
	_mesh(arch, HorseModel.loft(top, 10, {"up": Vector3.RIGHT, "cap": true, "rows": 42}), steel)
	_mesh(arch, HorseModel.loft(low, 8, {"up": Vector3.RIGHT, "cap": true, "rows": 42}), steel)
	for i2 in n:
		var a: Vector3 = (top[i2] as Array)[0]
		var b: Vector3 = (low[i2 + 1] as Array)[0]
		var c: Vector3 = (low[i2] as Array)[0]
		_tube(arch, a, b, 0.07, steel, 6)
		_tube(arch, a, c, 0.07, steel, 6)
	for z2: float in [za, zb]:
		_mesh(arch, HorseModel.loft([[Vector3(0.0, 0.0, z2), 1.0, 1.0], [Vector3(0.0, 0.5, z2), 0.8, 0.8], [Vector3(0.0, 2.6, z2), 0.55, 0.55], [Vector3(0.0, 3.6, z2), 0.42, 0.42]], 10, {"up": Vector3.FORWARD, "cap": true}), dark)
		for b2 in 3:
			var ring := TorusMesh.new()
			ring.inner_radius = 0.62 - float(b2) * 0.07
			ring.outer_radius = 0.74 - float(b2) * 0.07
			ring.rings = 20
			ring.ring_segments = 6
			_mesh(arch, ring, _lit(Color(0.1, 0.9, 1.0) if b2 != 1 else Color(1.0, 0.1, 0.8), 2.4), Vector3(0.0, 0.9 + float(b2) * 0.75, z2), false)
	# sign box at the crown, readable from both directions
	var sign_y := 6.85
	_mesh(arch, HorseModel.loft([[Vector3(0.0, sign_y, -5.2), 0.3, 0.45], [Vector3(0.0, sign_y, -4.8), 0.4, 0.85], [Vector3(0.0, sign_y, 4.8), 0.4, 0.85], [Vector3(0.0, sign_y, 5.2), 0.3, 0.45]], 12, {"up": Vector3.UP, "cap": true}), dark)
	for hz: float in [-4.0, 0.0, 4.0]:
		var ht := (hz - za) / (zb - za)
		_tube(arch, Vector3(0.0, sign_y + 0.8, hz), Vector3(0.0, 2.2 + 6.6 * pow(sin(PI * ht), 0.75), hz), 0.05, steel, 6)
	_label(arch, "FINISH", Vector3(-0.44, sign_y, 0.0), -PI * 0.5, Color(2.3, 2.3, 2.3), 160, 0.0095)
	_label(arch, "FINISH", Vector3(0.44, sign_y, 0.0), PI * 0.5, Color(2.3, 2.3, 2.3), 160, 0.0095)
	# holographic chequered curtain over the line
	var holo := QuadMesh.new()
	holo.size = Vector2(track_width, 4.6)
	var hm := _mesh(arch, holo, _shader_mat(HOLO_SHADER), Vector3(0.0, 3.5, 0.0), false)
	hm.rotation.y = PI * 0.5
	_merge_static(arch)

# ---- trees, flood lights, far-side boards ----

## A broadleaf tree: bent trunk with three limbs under a canopy of noise-lumped leaf clumps, shaded darker underneath.
func _tree_mesh() -> ArrayMesh:
	var am := ArrayMesh.new()
	var wood := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk: ArrayMesh = HorseModel.loft([[Vector3(0.0, 0.0, 0.0), 0.5, 0.5], [Vector3(0.0, 0.5, 0.0), 0.33, 0.33], [Vector3(0.08, 2.2, 0.03), 0.26, 0.26], [Vector3(-0.03, 3.9, 0.1), 0.2, 0.2], [Vector3(0.05, 5.4, 0.0), 0.1, 0.1]], 8, {"up": Vector3.FORWARD})
	wood.append_from(trunk, 0, Transform3D.IDENTITY)
	for limb: Array in [[Vector3(0.05, 2.5, 0.0), Vector3(1.7, 4.3, 0.5)], [Vector3(0.0, 2.9, 0.05), Vector3(-1.5, 4.6, -0.8)], [Vector3(0.0, 3.3, 0.0), Vector3(0.2, 4.9, -1.6)]]:
		var a: Vector3 = limb[0]
		var b: Vector3 = limb[1]
		wood.append_from(HorseModel.loft([[a, 0.15, 0.15], [a.lerp(b, 0.5) + Vector3(0.0, 0.25, 0.0), 0.11, 0.11], [b, 0.05, 0.05]], 6, {"up": Vector3.FORWARD}), 0, Transform3D.IDENTITY)
	wood.generate_normals()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, wood.commit_to_arrays())
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = 0.55
	var rng := RandomNumberGenerator.new()
	rng.seed = 4411
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 11
	var rings := 7
	var dark := Color(0.34, 0.5, 0.3)
	var lit := Color(1.0, 1.0, 0.92)
	for c in 17:
		# clumps sit on a domed shell round the limbs, a few fill the middle
		var ang := float(c) * 2.399963 + rng.randf() * 0.4
		var up_t := rng.randf()
		var shell := 1.0 if c < 13 else 0.35
		var centre := Vector3(cos(ang) * 2.15 * shell * sqrt(1.0 - up_t * up_t * 0.75), 4.3 + up_t * 2.5, sin(ang) * 2.15 * shell * sqrt(1.0 - up_t * up_t * 0.75))
		var rad := rng.randf_range(1.0, 1.55) * (1.0 if c < 13 else 1.25)
		var squash := rng.randf_range(0.72, 0.9)
		var tint := rng.randf_range(0.88, 1.1)
		var grid: Array[PackedVector3Array] = []
		for i in rings + 1:
			var lat := PI * float(i) / float(rings)
			var row := PackedVector3Array()
			for j in seg + 1:
				var lon := TAU * float(j % seg) / float(seg)
				var dir := Vector3(sin(lat) * cos(lon), cos(lat), sin(lat) * sin(lon))
				var lump := 1.0 + 0.26 * noise.get_noise_3dv(dir * 2.6 + centre * 1.7) + 0.1 * noise.get_noise_3dv(dir * 7.0 + centre)
				row.append(centre + Vector3(dir.x, dir.y * squash, dir.z) * rad * lump)
			grid.append(row)
		for i2 in rings:
			for j2 in seg:
				for v: Array in [[i2, j2], [i2, j2 + 1], [i2 + 1, j2], [i2, j2 + 1], [i2 + 1, j2 + 1], [i2 + 1, j2]]:
					var pt: Vector3 = grid[int(v[0])][int(v[1])]
					var h := clampf((pt.y - 3.4) / 4.6, 0.0, 1.0)
					var shade := dark.lerp(lit, h * h * (3.0 - 2.0 * h))
					st.set_color(Color(shade.r * tint, shade.g * tint, shade.b * tint, 1.0))
					st.add_vertex(pt)
	st.generate_normals()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays())
	am.surface_set_material(0, _textured(Color(0.3, 0.21, 0.14), 0.9, 0.6, 0.0, "rail_wood"))
	var leaf := _textured(Color(0.26, 0.52, 0.2), 0.85, 0.35, 0.0, "grass_infield")
	leaf.vertex_color_use_as_albedo = true
	leaf.backlight_enabled = true
	leaf.backlight = Color(0.25, 0.4, 0.1)
	am.surface_set_material(1, leaf)
	return am

func _mk_surroundings() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9917
	var half := track_width * 0.5
	# tree belt round the far side and both turns, plus a few behind the chute
	var xforms: Array[Transform3D] = []
	var q0 := 4.0
	var q1 := PI * turn_radius * 2.0 + straight_length - 4.0
	for i in tree_count:
		var q := lerpf(q0, q1, (float(i) + rng.randf()) / float(maxi(tree_count, 1)))
		var pos: Vector3 = _track_point(_len_first + q, half + rng.randf_range(14.0, 44.0))[0]
		if pos.x < -_hl + 6.0 and pos.x > -_hl - chute_length - 8.0 and absf(pos.z - turn_radius) < half + 8.0:
			continue # the start chute runs through here
		if pos.z > turn_radius * 0.4 and pos.x > _hl:
			continue # keep the end of the stands and the EXIT gate open
		var sc := rng.randf_range(1.2, 2.3)
		xforms.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc * rng.randf_range(0.9, 1.25), sc)), pos))
	for i2 in 14:
		var sc2 := rng.randf_range(1.3, 2.2)
		xforms.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc2, sc2, sc2)), Vector3(-_hl - chute_length - rng.randf_range(10.0, 34.0), 0.0, turn_radius + rng.randf_range(-36.0, 40.0))))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _tree_mesh()
	mm.instance_count = xforms.size()
	for i3 in xforms.size():
		mm.set_instance_transform(i3, xforms[i3])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Trees"
	mmi.multimesh = mm
	world_root.add_child(mmi)
	# LED perimeter boards behind the outer rail of turn 1, the back straight and turn 2
	var pts := PackedVector3Array()
	var q2 := 6.0
	var q_end := PI * turn_radius + straight_length + PI * turn_radius * 0.55
	while q2 < q_end:
		pts.append(_track_point(_len_first + q2, half + 4.2)[0])
		q2 += 2.5
	_mesh(world_root, _ribbon_mesh(pts, 0.25, 1.55, 10.0), _shader_mat(RIBBON_SHADER, {"speed": 0.35}), Vector3.ZERO, false)
	var back := PackedVector2Array([Vector2(-0.06, 0.0), Vector2(0.06, 0.0), Vector2(0.06, 1.62), Vector2(-0.06, 1.62)])
	var shifted := PackedVector3Array()
	var q3 := 6.0
	while q3 < q_end:
		shifted.append(_track_point(_len_first + q3, half + 4.32)[0])
		q3 += 2.5
	_mesh(world_root, _extrude_along(shifted, false, back, 1.0), _paint(Color(0.08, 0.09, 0.11), 0.5, 0.5, true))
	# flood-light masts at the four corners
	var steel := _textured(Color(0.75, 0.77, 0.8), 0.4, 0.4, 0.6, "rail_painted_metal")
	var lamp_mat := _lit(Color(1.0, 0.97, 0.88), 1.4)
	for cxs: float in [-1.0, 1.0]:
		for czs: float in [-1.0, 1.0]:
			var base := Vector3(cxs * (_hl + turn_radius * 0.75 + half + 12.0), 0.0, czs * (turn_radius * 0.72 + half + 12.0))
			if czs > 0.0 and cxs < 0.0:
				base = Vector3(-_hl - chute_length * 0.55, 0.0, turn_radius + half + 14.0)
			var mast := _group(world_root, "FloodMast", base)
			_mesh(mast, HorseModel.loft([[Vector3(0.0, 0.0, 0.0), 0.9, 0.9], [Vector3(0.0, 1.0, 0.0), 0.6, 0.6], [Vector3(0.0, 16.0, 0.0), 0.42, 0.42], [Vector3(0.0, 33.0, 0.0), 0.24, 0.24]], 10, {"up": Vector3.FORWARD, "cap": true}), steel)
			var headn := _group(mast, "Lamps", Vector3(0.0, 33.5, 0.0))
			headn.look_at_from_position(base + Vector3(0.0, 33.5, 0.0), Vector3(base.x * 0.45, 0.0, base.z * 0.2), Vector3.UP)
			_mesh(headn, _extrude_x(PackedVector2Array([Vector2(-0.3, -1.9), Vector2(0.0, -1.9), Vector2(0.0, 1.9), Vector2(-0.3, 1.9)]), -3.4, 3.4), _paint(Color(0.1, 0.1, 0.12), 0.5, 0.6, true)).rotation.y = PI
			var bulb := SphereMesh.new()
			bulb.radius = 0.3
			bulb.height = 0.36
			bulb.radial_segments = 8
			bulb.rings = 4
			for bx in 7:
				for by in 4:
					_mesh(headn, bulb, lamp_mat, Vector3(-2.7 + float(bx) * 0.9, -1.35 + float(by) * 0.9, -0.05), false)
			_merge_static(mast)

# ---- bounds for the walk to the EXIT after the race ----

func _wall(a: Vector3, b: Vector3) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(maxf(absf(b.x - a.x), 0.5), 6.0, maxf(absf(b.z - a.z), 0.5))
	cs.shape = bx
	sb.add_child(cs)
	sb.position = Vector3((a.x + b.x) * 0.5, 3.0, (a.z + b.z) * 0.5)
	world_root.add_child(sb)

func _mk_bounds() -> void:
	var zi := turn_radius - track_width * 0.5 + 0.2
	var zo := turn_radius + track_width * 0.5 - 0.2
	var xa := _finish_x - 8.0
	var xb := _hl + 2.0
	var g := exit_gap_width * 0.5
	_wall(Vector3(xa, 0.0, zi), Vector3(xb, 0.0, zi))
	_wall(Vector3(xa, 0.0, zo), Vector3(_exit_x - g, 0.0, zo))
	_wall(Vector3(_exit_x + g, 0.0, zo), Vector3(xb, 0.0, zo))
	_wall(Vector3(xa, 0.0, zi), Vector3(xa, 0.0, zo))
	_wall(Vector3(xb, 0.0, zi), Vector3(xb, 0.0, zo))
	_wall(Vector3(_exit_x - g, 0.0, zo), Vector3(_exit_x - g, 0.0, zo + 6.0))
	_wall(Vector3(_exit_x + g, 0.0, zo), Vector3(_exit_x + g, 0.0, zo + 6.0))
	_wall(Vector3(_exit_x - g, 0.0, zo + 6.0), Vector3(_exit_x + g, 0.0, zo + 6.0))

## The game's standard EXIT portal, moved to a gap in the outer rail past the finish line and turned to face the track.
func _build_exit() -> void:
	super._build_exit()
	var pivot := _group(self, "ExitGatePivot")
	for n: Node in [get_node_or_null("ExitPortal"), exit_trigger, exit_blocker]:
		if n != null:
			remove_child(n)
			pivot.add_child(n)
	var at := Vector3(_exit_x, 0.0, turn_radius + track_width * 0.5 + 2.6)
	pivot.transform = Transform3D(Basis(Vector3.UP, PI), at) * Transform3D(Basis(), -Vector3(0.0, 0.0, EXIT_Z + 1.2))
	# wing rails that funnel from the gap in the outer rail to the portal
	var white := _paint(Color(0.94, 0.94, 0.91), 0.35, 0.1, true, "rail_wood")
	var zo := turn_radius + track_width * 0.5
	for s: float in [-1.0, 1.0]:
		var a := Vector3(_exit_x + s * exit_gap_width * 0.5, 0.0, zo)
		var b := Vector3(_exit_x + s * 2.3, 0.0, zo + 2.5)
		_tube(world_root, a + Vector3(0.0, 1.12, 0.0), b + Vector3(0.0, 1.12, 0.0), 0.06, white, 8)
		_tube(world_root, a + Vector3(0.0, 0.6, 0.0), b + Vector3(0.0, 0.6, 0.0), 0.04, white, 6)
		_tube(world_root, a, a + Vector3(0.0, 1.15, 0.0), 0.06, white, 8)
		_tube(world_root, b, b + Vector3(0.0, 1.15, 0.0), 0.06, white, 8)

func _hidden_chest_pos() -> Vector3:
	return Vector3(_finish_x + 24.0, 0.0, turn_radius - track_width * 0.5 + 1.3)

func _spawn_hidden_chest() -> void:
	var zi := turn_radius - track_width * 0.5 + 1.0
	HiddenChest.spawn(self, _hidden_chest_pos(), 0.0, Rect2(_finish_x - 6.0, zi, _hl - _finish_x + 6.0, track_width - 2.0))

func _start_prompt() -> String:
	return "PRESS THE SHOWN KEY IN TIME TO KICK"

func _counter_text() -> String:
	if _phase == Phase.INTRO or _phase == Phase.COUNTDOWN:
		return "TECHNO DERBY // GATE %d" % player_gate
	return "POSITION %d / %d   //   KICKS %d / %d   //   MISSES %d" % [_live_pos, horse_count, _hits, qte_count, _misses]

# ================================================================ horses

func _mk_horses() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var marks: Array[float] = []
	for m: float in rival_miss_marks:
		marks.append(m)
	while marks.size() < horse_count - 1:
		marks.append(float(marks.size()) + 0.5)
	marks.resize(horse_count - 1)
	marks.shuffle()
	var looks: Array = RIVAL_LOOKS.duplicate()
	looks.shuffle()
	var rival := 0
	for g in horse_count:
		var is_player := g == player_gate - 1
		var node: Node3D = HorseModel.new()
		node.name = "TechnoHorse%d" % (g + 1)
		node.set("saddle_number", g + 1)
		node.set("detail_kit", _kit)
		node.set("dust_color", Color(0.76, 0.62, 0.48, 0.3))
		var h: Dictionary = {"node": node, "gate": g, "is_player": is_player, "s": 0.0, "finished": false, "place": 0, "stride": rng.randf(), "k": 0.0, "lean": 0.0, "seed": rng.randf() * 20.0, "coast": 0.0, "v_fin": 0.0, "cross_s": 0.0}
		if is_player:
			node.set("horse_scale", player_horse_scale)
			node.set("saddle_cloth_color", Color(0.05, 0.08, 0.16))
			node.set("number_color", Color(0.4, 1.0, 1.0))
			_player_horse = h
		else:
			var look: Array = looks[rival % looks.size()]
			node.set("horse_scale", rival_horse_scale * rng.randf_range(0.97, 1.03))
			node.set("armor_color", look[0])
			node.set("glow_a", look[1])
			node.set("glow_b", look[2])
			node.set("saddle_cloth_color", look[3])
			node.set("with_jockey", true)
			node.set("jockey_primary", look[4])
			node.set("jockey_secondary", look[5])
			h["mark"] = marks[rival]
			h["swing"] = rng.randf_range(-rival_pace_swing, rival_pace_swing) * (0.5 if marks[rival] < 2.0 else 1.0)
			rival += 1
		h["runout"] = runout_distance - (3.6 if g % 2 == 1 else 0.0) + rng.randf_range(-0.4, 0.4)
		world_root.add_child(node)
		_horses.append(h)
		_place_horse(h, 0.0)
	_plan_race()

## Works out every rival's finishing time and when the prompts pop up.
func _music_available() -> bool:
	return music_sync and (ResourceLoader.exists(music_path) or FileAccess.file_exists(music_path))

func _plan_race() -> void:
	if _music_available():
		# every prompt hit = the line is crossed at music_finish_time (the sprint is 90 m of kicks, the rest is the base speed)
		race_base_speed = (_finish_s - float(qte_count) * kick_boost_distance) / maxf(music_finish_time - launch_time, 1.0)
	var best_tw := (_finish_s - float(qte_count) * kick_boost_distance) / race_base_speed
	for h: Dictionary in _horses:
		if not bool(h["is_player"]):
			h["T"] = (_finish_s - (float(qte_count) - float(h["mark"])) * kick_boost_distance) / race_base_speed
	var last := best_tw + launch_time - qte_window - kick_boost_time - 0.7
	var gap := maxf((last - qte_first_delay) / float(maxi(qte_count - 1, 1)), qte_window + 0.3)
	var jit := clampf(minf(qte_spacing_jitter, (gap - qte_window - 0.4) * 0.5), 0.0, 5.0)
	_qte_times.clear()
	for i in qte_count:
		var edge := i == 0 or i == qte_count - 1
		_qte_times.append(qte_first_delay + gap * float(i) + (0.0 if edge else randf_range(-jit, jit)))
	if _music_available() and music_qte_times.size() == qte_count:
		_qte_times.clear()
		for t: float in music_qte_times:
			_qte_times.append(t + randf_range(-music_qte_jitter, music_qte_jitter))

func _place_horse(h: Dictionary, delta: float) -> void:
	var s: float = h["s"]
	var g: int = h["gate"]
	var settle := smoothstep(14.0, 95.0, s)
	var k: float = h["k"]
	var lat := lerpf(_gate_lat(g), _race_lat(g), settle) + sin(_race_t * 0.7 + float(h["seed"])) * 0.13 * k * settle
	var tp: Array = _track_point(s, lat)
	var tan: Vector3 = tp[1]
	var lean_to := 1.0 if _in_turn(s) else 0.0
	h["lean"] = lerpf(float(h["lean"]), lean_to, clampf(delta * 3.0, 0.0, 1.0))
	var b := Basis.looking_at(tan, Vector3.UP) * Basis(Vector3.BACK, deg_to_rad(turn_lean_deg) * float(h["lean"]) * k)
	var node: Node3D = h["node"]
	node.transform = Transform3D(b, tp[0] as Vector3)
	node.call("pose", float(h["stride"]), k)

func _player_s() -> float:
	var s := race_base_speed * _tw
	for k: float in _kicks:
		var x := clampf((_tw - k) / maxf(kick_boost_time, 0.05), 0.0, 1.0)
		s += kick_boost_distance * (1.0 - (1.0 - x) * (1.0 - x))
	return s

func _advance_horses(delta: float) -> void:
	for h: Dictionary in _horses:
		var prev: float = h["s"]
		var s := prev
		if not bool(h["finished"]):
			if bool(h["is_player"]) and not h.has("rush"):
				s = _player_s()
			elif h.has("rush"):
				h["rush"] = float(h["rush"]) - delta
				s = prev + (_finish_s + 0.05 - prev) / maxf(float(h["rush"]) + delta, delta) * delta
			else:
				var u := _tw / float(h["T"])
				s = _finish_s * (u + float(h["swing"]) * u * (1.0 - u))
			s = maxf(s, prev)
			if s >= _finish_s:
				h["finished"] = true
				_finish_count += 1
				h["place"] = _finish_count
				h["v_fin"] = clampf((s - prev) / maxf(delta, 0.001), race_base_speed * 0.85, 40.0)
				h["cross_s"] = s
				h["coast"] = 0.0
				if _finish_count <= 3 and not _photo_over:
					_photo_cross(h, _finish_count)
				if bool(h["is_player"]):
					_on_player_finished()
		else:
			h["coast"] = float(h["coast"]) + delta
			var run: float = h["runout"]
			var u2 := clampf(float(h["coast"]) / (2.0 * run / float(h["v_fin"])), 0.0, 1.0)
			s = float(h["cross_s"]) + run * (1.0 - (1.0 - u2) * (1.0 - u2))
		var speed := (s - prev) / maxf(delta, 0.001)
		h["s"] = s
		h["stride"] = float(h["stride"]) + (s - prev) / maxf(gallop_stride_metres, 0.5)
		h["k"] = lerpf(float(h["k"]), clampf(speed / (race_base_speed * 0.8), 0.0, 1.0), clampf(delta * 6.0, 0.0, 1.0))
		_place_horse(h, delta)
	# live position of the player
	var ahead := 0
	var ps: float = _player_horse["s"]
	for h2: Dictionary in _horses:
		if h2 == _player_horse:
			continue
		if bool(_player_horse["finished"]):
			if bool(h2["finished"]) and int(h2["place"]) < int(_player_horse["place"]):
				ahead += 1
		elif bool(h2["finished"]) or float(h2["s"]) > ps:
			ahead += 1
	if ahead + 1 != _live_pos:
		_live_pos = ahead + 1
		_update_counter()

# ================================================================ rider, camera

func _post_build() -> void:
	_mk_race_hud()
	_update_tote()
	_race_cam = Camera3D.new()
	_race_cam.name = "RaceCamera"
	_race_cam.fov = cam_fov
	_race_cam.far = 900.0
	add_child(_race_cam)
	_race_cam.current = true
	if player != null:
		_mounted = true
		_seat_player()
		var yaw := PI * 0.5 + PI
		if player.has_method("enter_sitting_state"):
			player.call("enter_sitting_state", player.global_position, yaw)
		else:
			player.call("set_controls_enabled", false, false)
	_update_camera(1.0, true)
	if _snd_crowd != null:
		_snd_crowd.play()

func _seat_player() -> void:
	if player == null or _player_horse.is_empty():
		return
	var node: Node3D = _player_horse["node"]
	var seat: Transform3D = node.call("seat_global")
	var b := seat.basis.orthonormalized()
	player.global_position = seat.origin + b * rider_seat_offset
	var fwd := -b.z
	var vis := player.get_node_or_null("Visual") as Node3D
	if vis != null:
		vis.rotation.y = atan2(-fwd.x, -fwd.z) + PI
		vis.rotation.x = deg_to_rad(rider_lean_deg) * (0.6 + 0.4 * float(_player_horse["k"]))

func _dismount() -> void:
	_mounted = false
	var node: Node3D = _player_horse["node"]
	var out := node.global_transform.basis.x.normalized()
	var spot := node.global_position + out * 1.25
	spot.y = 0.05
	var vis := player.get_node_or_null("Visual") as Node3D
	if vis != null:
		vis.rotation.x = 0.0
	player.global_position = spot
	player.set("velocity", Vector3.ZERO)
	# hand the view back looking down the track, the way the horse faces (the EXIT is ahead on the right)
	var pivot := player.get_node_or_null("CameraPivot") as Node3D
	if pivot != null:
		var ahead := -node.global_transform.basis.z
		pivot.rotation.y = atan2(-ahead.x, -ahead.z)
	player.call("set_controls_enabled", true, DisplayServer.get_name() != "headless")
	if player.has_method("_set_weapon_visible"):
		player.call("_set_weapon_visible", true)
	# rivals and the riderless horse now block the way like any solid thing
	for h: Dictionary in _horses:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = Vector3(0.75, 2.0, 2.5)
		cs.shape = bx
		cs.position = Vector3(0.0, 1.0, -0.35)
		sb.add_child(cs)
		(h["node"] as Node3D).add_child(sb)
	_cam_blend = 0.0

func _update_camera(delta: float, snap: bool = false) -> void:
	if _race_cam == null or _player_horse.is_empty():
		return
	var node: Node3D = _player_horse["node"]
	var fwd := -node.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := fwd.cross(Vector3.UP)
	var pos := node.global_position
	var in_gate := 1.0 - smoothstep(cam_back + 4.0, cam_back + 18.0, float(_player_horse["s"]))
	var want := pos - fwd * cam_back + Vector3.UP * lerpf(cam_height, minf(cam_height, cam_gate_height), in_gate) + right * lerpf(cam_side, cam_gate_side, in_gate)
	var look := pos + fwd * cam_look_ahead + Vector3.UP * 1.7
	if _phase == Phase.INTRO:
		# fly in from the front of the gate, round the outside, to the chase spot
		var t := clampf(_phase_t / maxf(intro_time, 0.1), 0.0, 1.0)
		var e := t * t * (3.0 - 2.0 * t)
		var from := pos + fwd * 15.0 + Vector3.UP * 5.5 + right * 13.0
		want = from.lerp(want, e)
		look = (pos + Vector3.UP * 1.6).lerp(look, e)
		snap = true
	var f := 1.0 if snap else clampf(delta * cam_follow_speed, 0.0, 1.0)
	_race_cam.global_position = _race_cam.global_position.lerp(want, f)
	var shake := _kick_punch * 0.05
	_race_cam.look_at(look + Vector3(sin(_race_t * 61.0), cos(_race_t * 47.0), 0.0) * shake, Vector3.UP)
	_race_cam.fov = cam_fov + cam_kick_fov * _kick_punch

# ================================================================ race flow

func _process_car(delta: float) -> void:
	_phase_t += delta
	_kick_punch = maxf(_kick_punch - delta * 1.4, 0.0)
	_cheer_spike = maxf(_cheer_spike - delta * 0.55, 0.0)
	match _phase:
		Phase.INTRO:
			for h: Dictionary in _horses:
				_place_horse(h, delta)
			if _phase_t >= intro_time:
				_phase = Phase.COUNTDOWN
				_phase_t = 0.0
		Phase.COUNTDOWN:
			for h2: Dictionary in _horses:
				_place_horse(h2, delta)
			var step := int(floor(_phase_t / maxf(countdown_step, 0.1)))
			if step != _count_shown:
				_count_shown = step
				if step < 3:
					_show_big(str(3 - step), "", Color(1.0, 1.0, 1.0), countdown_step)
					_play(_snd_prompt, 0.8)
				else:
					_start_race()
		Phase.PHOTO:
			_photo_t += delta
			if _photo_open and _photo_t > photo_view_time:
				_end_photo_finish()
		Phase.RACING, Phase.COASTING, Phase.DONE:
			_race_t += delta
			_tw = _race_t - launch_time * (1.0 - exp(-_race_t / maxf(launch_time, 0.05)))
			_advance_horses(delta)
			if _phase == Phase.RACING and not bool(_player_horse["finished"]):
				_update_qte(delta)
			elif _phase == Phase.COASTING:
				# dismount once the whole field has pulled up, so nobody gallops through the rider on foot
				var all_stopped := true
				for h3: Dictionary in _horses:
					if not bool(h3["finished"]) or float(h3["coast"]) < 2.0 * float(h3["runout"]) / float(h3["v_fin"]):
						all_stopped = false
						break
				if all_stopped:
					_done_wait += delta
					if _done_wait > 0.6:
						_finish_car()
			_tote_timer -= delta
			if _tote_timer <= 0.0:
				_tote_timer = 0.3
				_update_tote()
	if _mounted:
		_seat_player()
	if _cam_blend >= 0.0:
		_blend_camera_back(delta)
	else:
		_update_camera(delta)
	_update_music(delta)
	# crowd: louder near the line and on every kick
	var near := 0.0
	if _phase == Phase.RACING:
		near = smoothstep(_finish_s - 110.0, _finish_s - 10.0, float(_player_horse["s"])) * 0.5
	var target := clampf(crowd_base_cheer + near + _cheer_spike, 0.0, 1.0)
	_cheer = lerpf(_cheer, target, clampf(delta * 3.0, 0.0, 1.0))
	if _crowd_mat != null:
		_crowd_mat.set_shader_parameter("cheer", _cheer)
	if _snd_crowd != null:
		_snd_crowd.volume_db = linear_to_db(maxf(crowd_volume * (0.35 + 0.9 * _cheer), 0.0001))
	var k: float = _player_horse["k"]
	var running := k > 0.2 and _phase != Phase.DONE and _phase != Phase.PHOTO
	if _snd_hooves != null:
		if running and not _snd_hooves.playing:
			_snd_hooves.play()
		elif not running and _snd_hooves.playing:
			_snd_hooves.stop()
		_snd_hooves.pitch_scale = clampf(0.85 + 0.3 * k, 0.5, 2.0)
		_snd_hooves.volume_db = linear_to_db(maxf(field_volume * k * k, 0.0001))
	_update_hoofbeats(running, k)

## One thud per hoof strike, fired when the player's stride phase crosses each beat.
func _update_hoofbeats(running: bool, k: float) -> void:
	if _hoof_pool.is_empty() or _player_horse.is_empty():
		return
	var ph: float = fposmod(float(_player_horse["stride"]), 1.0)
	if _hoof_last_phase < 0.0:
		_hoof_last_phase = ph
		return
	var prev := _hoof_last_phase
	_hoof_last_phase = ph
	if not running:
		return
	for bi in hoof_beat_phases.size():
		var bp: float = fposmod(hoof_beat_phases[bi], 1.0)
		var crossed := (prev <= bp and ph >= bp) if prev <= ph else (bp >= prev or bp <= ph)
		if not crossed:
			continue
		var dbl := bi == 1
		var bank := _hoof_doubles if dbl else _hoof_singles
		var pl: AudioStreamPlayer = _hoof_pool[_hoof_pool_i]
		_hoof_pool_i = (_hoof_pool_i + 1) % _hoof_pool.size()
		pl.stream = bank[randi() % bank.size()]
		pl.pitch_scale = (0.9 + 0.2 * k) * (1.0 + randf_range(-hoof_pitch_variation, hoof_pitch_variation))
		var vol := hoof_volume * (0.35 + 0.65 * k) * (1.0 + randf_range(-hoof_volume_variation, hoof_volume_variation))
		pl.volume_db = linear_to_db(maxf(vol, 0.0001))
		pl.play()

func _start_race() -> void:
	_phase = Phase.RACING
	_phase_t = 0.0
	_race_t = 0.0
	_tw = 0.0
	_open_gate()
	_start_music()
	_show_big("GO!", "KICK ON EVERY PROMPT", Color(0.4, 1.0, 0.5), 1.1)
	_play(_snd_bell, 1.0)
	_cheer_spike = 0.6
	_update_counter()

## Song clock while the race song plays (so the prompts follow the music), else the race clock.
func _qte_now() -> float:
	return _music_t if _music != null else _race_t

## Song time at which the cues say the horse should be at race progress p (0..1).
func _music_time_for(p: float) -> float:
	var n := mini(music_cue_times.size(), music_cue_progress.size())
	if n < 2:
		return p * music_finish_time
	for i in range(1, n):
		if p <= music_cue_progress[i]:
			var a := music_cue_progress[i - 1]
			var u := clampf((p - a) / maxf(music_cue_progress[i] - a, 0.0001), 0.0, 1.0)
			return lerpf(music_cue_times[i - 1], music_cue_times[i], u)
	return music_cue_times[n - 1]

func _start_music() -> void:
	if not music_sync or _music != null:
		return
	var stream: AudioStreamMP3 = null
	if ResourceLoader.exists(music_path):
		stream = load(music_path) as AudioStreamMP3
	if stream == null and FileAccess.file_exists(music_path):
		var raw := FileAccess.get_file_as_bytes(music_path)
		if raw.size() > 0:
			stream = AudioStreamMP3.new()
			stream.data = raw
	if stream == null:
		push_warning("HorseCar: race song not found: " + music_path)
		return
	stream.loop = false
	_music = AudioStreamPlayer.new()
	_music.name = "RaceMusic"
	_music.stream = stream
	_music.bus = &"Music" if AudioServer.get_bus_index("Music") != -1 else &"Master"
	_music.volume_db = music_volume_db
	add_child(_music)
	_music_t = 0.0
	_music.play()

## Silences the default car song (CarAmbientMusic adds it to this scene) and keeps the race song locked to distance.
func _update_music(delta: float) -> void:
	var amb := get_node_or_null("AmbientCarMusic")
	if amb != null:
		amb.queue_free()
	if _music == null or not is_instance_valid(_music):
		return
	var rate := 1.0
	if _phase == Phase.RACING:
		var p := clampf(float(_player_horse["s"]) / maxf(_finish_s, 1.0), 0.0, 1.0)
		rate = clampf(1.0 + (_music_time_for(p) - _music_t) * music_rate_gain, 1.0 - music_max_rate_change, 1.0 + music_max_rate_change)
	_music.pitch_scale = lerpf(_music.pitch_scale, rate, clampf(delta * 3.0, 0.0, 1.0))
	_music_t += delta * _music.pitch_scale

func _update_qte(delta: float) -> void:
	if _qte_active:
		_qte_left -= delta
		var f := clampf(_qte_left / maxf(qte_window, 0.01), 0.0, 1.0)
		_qte_bar.size.x = 300.0 * f
		_qte_bar.color = Color(0.2, 1.0, 1.0).lerp(Color(1.0, 0.15, 0.3), 1.0 - f)
		if _qte_left <= 0.0:
			_resolve_qte(false, "TOO SLOW")
	elif _qte_index < _qte_times.size() and _qte_now() >= _qte_times[_qte_index]:
		_qte_active = true
		_qte_left = qte_window
		var pick := _qte_key
		for i in 8:
			pick = qte_keys[randi() % maxi(qte_keys.size(), 1)]
			if pick != _qte_key:
				break
		_qte_key = pick
		_qte_letter.text = _qte_key
		_qte_title.text = "KICK!  %d / %d" % [_qte_index + 1, qte_count]
		_qte_style.border_color = Color(0.2, 1.0, 1.0)
		_qte_root.visible = true
		_qte_root.modulate.a = 1.0
		_qte_cap.scale = Vector2(1.45, 1.45)
		create_tween().tween_property(_qte_cap, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_qte_note.text = ""
		_play(_snd_prompt, 1.25)

func _resolve_qte(hit: bool, note: String) -> void:
	_qte_active = false
	_qte_index += 1
	if hit:
		_hits += 1
		_kicks.append(_tw)
		_kick_punch = 1.0
		_cheer_spike = maxf(_cheer_spike, 0.45)
		(_player_horse["node"] as Node3D).call("kick_flash")
		_qte_style.border_color = Color(0.3, 1.0, 0.4)
		_qte_note.add_theme_color_override("font_color", Color(0.4, 1.0, 0.5))
		_play(_snd_kick, randf_range(0.95, 1.08))
	else:
		_misses += 1
		_qte_style.border_color = Color(1.0, 0.2, 0.25)
		_qte_note.add_theme_color_override("font_color", Color(1.0, 0.3, 0.3))
		_play(_snd_miss, 1.0)
	_qte_note.text = note
	_qte_bar.size.x = 0.0
	var tw := create_tween()
	tw.tween_interval(0.28)
	tw.tween_property(_qte_root, "modulate:a", 0.0, 0.2)
	_update_counter()

## Place from the number of misses: 1 + the rivals whose mark is below it (0 -> 1st, 1 -> 2nd, 2-3 -> 3rd, 4+ -> 4th+).
func _place_for_misses(misses: int) -> int:
	var place := 1
	for h: Dictionary in _horses:
		if not bool(h["is_player"]) and float(h["mark"]) < float(misses):
			place += 1
	return place

func _on_player_finished() -> void:
	_qte_active = false
	_qte_root.visible = false
	_misses = qte_count - _hits
	if _photo_over:
		return # the race was already ended by the photo finish; the player is just being brought home
	# the player crossed in the top 3: payout, EXIT and the end of the race wait for the photo collage (_end_photo_finish)
	_final_place = int(_player_horse["place"])
	_live_pos = _final_place
	_cheer_spike = 1.0
	var names: Array[String] = ["", "1ST PLACE", "2ND PLACE", "3RD PLACE"]
	_show_big(names[clampi(_final_place, 0, 3)], "PHOTO FINISH   //   MISSES %d" % _misses, Color(1.0, 0.85, 0.3) if _final_place == 1 else Color(0.5, 1.0, 1.0), 2.5)
	_play(_snd_fanfare, 1.0)
	_update_counter()
	_update_tote()

# ================================================================ photo finish

func _photo_flash() -> void:
	if _flash_rect == null:
		_flash_rect = ColorRect.new()
		_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		_flash_rect.color = Color(1.0, 1.0, 1.0, 1.0)
		_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hud.add_child(_flash_rect)
	_flash_rect.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(0.05)
	tw.tween_property(_flash_rect, "modulate:a", 0.0, photo_flash_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

## A horse of place 1-3 has just crossed: flash, shutter, and a real snapshot from a camera standing at the line.
func _photo_cross(h: Dictionary, place: int) -> void:
	_photo_flash()
	_play(_snd_shutter, randf_range(0.97, 1.03))
	_photo_tags[place] = "No. %d%s" % [int(h["gate"]) + 1, "  (YOU)" if bool(h["is_player"]) else ""]
	if place >= 3:
		# race over: freeze everything where it is
		_phase = Phase.PHOTO
		_photo_t = 0.0
		_qte_active = false
		_qte_root.visible = false
		_photo_want_collage = true
	var lat := _race_lat(int(h["gate"]))
	var tp: Array = _track_point(_finish_s, lat)
	var at: Vector3 = tp[0]
	var tan: Vector3 = tp[1]
	var infield := -tan.cross(Vector3.UP).normalized()
	var vp := SubViewport.new()
	vp.size = photo_size
	vp.world_3d = get_world_3d()
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	var cam := Camera3D.new()
	cam.fov = photo_fov
	cam.far = 900.0
	vp.add_child(cam)
	cam.current = true
	cam.global_position = at + infield * photo_cam_inset + Vector3.UP * photo_cam_height
	cam.look_at(at + Vector3.UP * 1.5 - tan * 0.3, Vector3.UP)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = vp.get_texture().get_image() if is_instance_valid(vp) else null
	if img == null or img.is_empty():
		img = Image.create(photo_size.x, photo_size.y, false, Image.FORMAT_RGB8)
		img.fill(Color(0.1, 0.12, 0.15))
	if is_instance_valid(vp):
		vp.queue_free()
	_photos[place] = ImageTexture.create_from_image(img)
	if place < 3:
		_photo_popup(place)
	elif _photos.size() >= 3:
		await get_tree().create_timer(photo_flash_time * 0.8).timeout
		_open_collage()
	else:
		pass

func _make_polaroid(tex: Texture2D, place: int, pw: float) -> Panel:
	var pad := pw * 0.045
	var iw := pw - pad * 2.0
	var ih := iw * float(photo_size.y) / float(photo_size.x)
	var cap := pw * 0.15
	var p := Panel.new()
	p.size = Vector2(pw, pad + ih + cap)
	p.pivot_offset = p.size * 0.5
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.96, 0.95, 0.9)
	sb.set_corner_radius_all(int(pw * 0.012))
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	sb.shadow_size = int(pw * 0.035)
	sb.shadow_offset = Vector2(pw * 0.015, pw * 0.02)
	p.add_theme_stylebox_override("panel", sb)
	var tr := TextureRect.new()
	tr.texture = tex
	tr.position = Vector2(pad, pad)
	tr.size = Vector2(iw, ih)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(tr)
	var tags: Array[String] = ["", "1ST", "2ND", "3RD"]
	var lb := Label.new()
	lb.text = "%s     %s" % [tags[clampi(place, 0, 3)], str(_photo_tags.get(place, ""))]
	lb.position = Vector2(0.0, pad + ih)
	lb.size = Vector2(pw, cap)
	_style_label(lb, int(cap * 0.55), Color(0.1, 0.1, 0.14), Color(0.0, 0.0, 0.0, 0.0))
	p.add_child(lb)
	return p

func _photo_popup(place: int) -> void:
	var vs := get_viewport().get_visible_rect().size
	var pn := _make_polaroid(_photos[place], place, vs.x * 0.2)
	var home := Vector2(vs.x - pn.size.x - vs.x * 0.03, vs.y * (0.12 if place == 1 else 0.4))
	pn.position = home + Vector2(pn.size.x + vs.x * 0.05, 0.0)
	pn.rotation_degrees = 5.0 if place == 1 else -4.0
	hud.add_child(pn)
	var tw := create_tween()
	tw.tween_property(pn, "position", home, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(maxf(photo_popup_time - 0.6, 0.1))
	tw.tween_property(pn, "modulate:a", 0.0, 0.3)
	tw.tween_callback(pn.queue_free)

func _open_collage() -> void:
	if _photo_overlay != null or _phase != Phase.PHOTO:
		return
	var vs := get_viewport().get_visible_rect().size
	var ov := Control.new()
	ov.set_anchors_preset(Control.PRESET_FULL_RECT)
	ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(ov)
	_photo_overlay = ov
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.03, 0.05, 0.0)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ov.add_child(dim)
	create_tween().tween_property(dim, "color:a", 0.82, 0.3)
	var title := Label.new()
	title.text = "PHOTO FINISH"
	title.position = Vector2(vs.x * 0.03, vs.y * 0.03)
	title.size = Vector2(vs.x * 0.4, 70.0)
	_style_label(title, 54, Color(1.0, 1.0, 1.0), Color(0.02, 0.05, 0.08))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	ov.add_child(title)
	# sketch layout: 2nd upper-left (tilted counter-clockwise), 1st upper-right (clockwise, overlapping 2nd), 3rd bottom-centre (nearly level, overlapping 2nd's bottom)
	var order: Array[int] = [2, 1, 3]
	var spots := {2: Vector2(0.31, 0.42), 1: Vector2(0.633, 0.38), 3: Vector2(0.5, 0.725)}
	var tilts := {2: photo_tilt_2nd, 1: photo_tilt_1st, 3: photo_tilt_3rd}
	for i in order.size():
		var pl: int = order[i]
		var pn := _make_polaroid(_photos[pl], pl, vs.x * 0.32)
		var c: Vector2 = spots[pl]
		pn.position = Vector2(vs.x * c.x, vs.y * c.y) - pn.size * 0.5
		pn.rotation_degrees = float(tilts[pl])
		pn.modulate.a = 0.0
		pn.scale = Vector2(1.35, 1.35)
		ov.add_child(pn)
		var tw := create_tween().set_parallel(true)
		tw.tween_property(pn, "modulate:a", 1.0, 0.18).set_delay(0.25 * float(i))
		tw.tween_property(pn, "scale", Vector2.ONE, 0.3).set_delay(0.25 * float(i)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var hint := Label.new()
	hint.text = "PRESS ANY KEY TO CONTINUE"
	hint.position = Vector2(vs.x * 0.62, vs.y * 0.93)
	hint.size = Vector2(vs.x * 0.36, 40.0)
	_style_label(hint, 26, Color(0.6, 1.0, 1.0), Color(0.02, 0.05, 0.08))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ov.add_child(hint)
	_photo_t = 0.0
	_photo_open = true

## Collage dismissed (or timed out): payout, bring the rest of the field home, then the usual dismount + EXIT.
func _end_photo_finish() -> void:
	if _phase != Phase.PHOTO or not _photo_open:
		return
	_photo_open = false
	_photo_over = true
	if _photo_overlay != null:
		var ov := _photo_overlay
		_photo_overlay = null
		var tw := create_tween()
		tw.tween_property(ov, "modulate:a", 0.0, 0.3)
		tw.tween_callback(ov.queue_free)
	_misses = qte_count - _hits
	var crossed := bool(_player_horse["finished"])
	_final_place = int(_player_horse["place"]) if crossed else maxi(_finish_count + 1, 4)
	_live_pos = _final_place
	_payout = DataChips.grant_horse_race_payout(_final_place)
	_cheer_spike = 1.0
	var title: String = ["", "1ST PLACE", "2ND PLACE", "3RD PLACE"][_final_place] if _final_place <= 3 else "%dTH PLACE" % _final_place
	var sub: String = ("+%d DATA CHIPS" % _payout) if _payout > 0 else "NO PAYOUT // TOP 3 ONLY"
	_show_big(title, "%s   //   MISSES %d" % [sub, _misses], Color(1.0, 0.85, 0.3) if _final_place == 1 else Color(0.5, 1.0, 1.0), 4.0)
	if not crossed:
		_play(_snd_fanfare, 0.7)
	for h: Dictionary in _horses:
		if not bool(h["finished"]):
			h["rush"] = maxf((_finish_s + 0.05 - float(h["s"])) / maxf(photo_gather_speed, 1.0), 0.5)
	_phase = Phase.COASTING
	_update_counter()
	_update_tote()

func _finish_car() -> void:
	_phase = Phase.DONE
	_dismount()
	_unlock_exit()

func _blend_camera_back(delta: float) -> void:
	var pc := player.get("player_camera") as Camera3D
	if pc == null:
		_cam_blend = -1.0
		return
	_cam_blend += delta / 0.8
	if _cam_blend >= 1.0:
		_race_cam.current = false
		pc.current = true
		_cam_blend = -1.0
		return
	var e := _cam_blend * _cam_blend * (3.0 - 2.0 * _cam_blend)
	_race_cam.global_transform = _race_cam.global_transform.interpolate_with(pc.global_transform, clampf(e * 0.35 + delta * 4.0, 0.0, 1.0))
	_race_cam.fov = lerpf(_race_cam.fov, pc.fov, e)

func _update_tote() -> void:
	if _tote_label == null:
		return
	var order: Array = _horses.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if bool(a["finished"]) != bool(b["finished"]):
			return bool(a["finished"])
		if bool(a["finished"]):
			return int(a["place"]) < int(b["place"])
		return float(a["s"]) > float(b["s"]))
	if _final_place > 0:
		order.erase(_player_horse)
		order.insert(clampi(_final_place - 1, 0, order.size()), _player_horse)
	var lines := PackedStringArray()
	var tags: Array[String] = ["1ST", "2ND", "3RD", "4TH"]
	for i in mini(4, order.size()):
		var h: Dictionary = order[i]
		lines.append("%s   No. %d%s" % [tags[i], int(h["gate"]) + 1, "  << YOU" if bool(h["is_player"]) else ""])
	_tote_label.text = "\n".join(lines)

func _input(event: InputEvent) -> void:
	if _phase == Phase.PHOTO:
		var press := false
		if event is InputEventKey:
			press = (event as InputEventKey).pressed and not (event as InputEventKey).echo
		elif event is InputEventMouseButton:
			press = (event as InputEventMouseButton).pressed
		if _photo_open and _photo_t > 0.9 and press:
			get_viewport().set_input_as_handled()
			_end_photo_finish()
		return
	if _phase != Phase.RACING or not (event is InputEventKey):
		return
	var ek := event as InputEventKey
	if not ek.pressed or ek.echo:
		return
	var code := ek.keycode if ek.keycode != KEY_NONE else ek.physical_keycode
	var ch := OS.get_keycode_string(code).to_upper()
	if not qte_keys.has(ch):
		return
	get_viewport().set_input_as_handled()
	if not _qte_active:
		return
	if ch == _qte_key:
		_resolve_qte(true, "KICK!  +SPEED")
	elif qte_wrong_key_counts_as_miss:
		_resolve_qte(false, "WRONG KEY")

# ================================================================ HUD

func _mk_race_hud() -> void:
	var dark := Color(0.02, 0.05, 0.08)
	_big_label = _make_label(-250.0, -150.0, 84, Color(1.0, 1.0, 1.0), dark, Control.PRESET_CENTER)
	_big_label.add_theme_constant_override("outline_size", 14)
	_big_label.modulate.a = 0.0
	_sub_label = _make_label(-150.0, -105.0, 30, Color(0.6, 1.0, 1.0), dark, Control.PRESET_CENTER)
	_sub_label.modulate.a = 0.0
	_qte_root = Control.new()
	_qte_root.set_anchors_preset(Control.PRESET_CENTER)
	_qte_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_qte_root.visible = false
	hud.add_child(_qte_root)
	_qte_title = Label.new()
	var qo := qte_prompt_offset
	_qte_title.position = qo + Vector2(-220.0, 30.0)
	_qte_title.size = Vector2(440.0, 44.0)
	_style_label(_qte_title, 30, Color(0.5, 1.0, 1.0), dark)
	_qte_root.add_child(_qte_title)
	_qte_cap = Panel.new()
	_qte_cap.position = qo + Vector2(-66.0, 82.0)
	_qte_cap.size = Vector2(132.0, 132.0)
	_qte_cap.pivot_offset = Vector2(66.0, 66.0)
	_qte_cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_qte_style = StyleBoxFlat.new()
	_qte_style.bg_color = Color(0.03, 0.05, 0.09, 0.93)
	_qte_style.border_color = Color(0.2, 1.0, 1.0)
	_qte_style.set_border_width_all(6)
	_qte_style.set_corner_radius_all(20)
	_qte_style.shadow_color = Color(0.2, 1.0, 1.0, 0.45)
	_qte_style.shadow_size = 16
	_qte_cap.add_theme_stylebox_override("panel", _qte_style)
	_qte_root.add_child(_qte_cap)
	_qte_letter = Label.new()
	_qte_letter.set_anchors_preset(Control.PRESET_FULL_RECT)
	_style_label(_qte_letter, 92, Color(1.0, 1.0, 1.0), dark)
	_qte_cap.add_child(_qte_letter)
	var bar_bg := ColorRect.new()
	bar_bg.position = qo + Vector2(-152.0, 228.0)
	bar_bg.size = Vector2(304.0, 18.0)
	bar_bg.color = Color(0.0, 0.0, 0.0, 0.65)
	bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_qte_root.add_child(bar_bg)
	_qte_bar = ColorRect.new()
	_qte_bar.position = qo + Vector2(-150.0, 230.0)
	_qte_bar.size = Vector2(300.0, 14.0)
	_qte_bar.color = Color(0.2, 1.0, 1.0)
	_qte_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_qte_root.add_child(_qte_bar)
	_qte_note = Label.new()
	_qte_note.position = qo + Vector2(-220.0, 254.0)
	_qte_note.size = Vector2(440.0, 40.0)
	_style_label(_qte_note, 28, Color(0.4, 1.0, 0.5), dark)
	_qte_root.add_child(_qte_note)

func _show_big(text: String, sub: String, col: Color, hold: float) -> void:
	_big_label.text = text
	_big_label.add_theme_color_override("font_color", col)
	_sub_label.text = sub
	for l: Label in [_big_label, _sub_label]:
		l.modulate.a = 1.0
		var tw := create_tween()
		tw.tween_interval(maxf(hold - 0.25, 0.05))
		tw.tween_property(l, "modulate:a", 0.0, 0.25)

# ================================================================ sound (synthesised, no audio files)

func _wav(data: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(data.size() * 2)
	for i in data.size():
		bytes.encode_s16(i * 2, int(clampf(data[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = int(SR)
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = data.size()
	return w

func _speaker(stream: AudioStream, linear: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = linear_to_db(maxf(linear, 0.0001))
	add_child(p)
	return p

func _play(p: AudioStreamPlayer, pitch: float) -> void:
	if p == null:
		return
	p.pitch_scale = pitch
	p.play()

## One hoof strike on dirt, ~0.2 s. A double is two hooves landing 10-22 ms apart.
func _make_hoof(rng: RandomNumberGenerator, dbl: bool) -> PackedFloat32Array:
	var n := int(SR * 0.22)
	var out := PackedFloat32Array()
	out.resize(n)
	var strikes := 2 if dbl else 1
	for si in strikes:
		var off := 0 if si == 0 else int(SR * rng.randf_range(0.010, 0.022))
		var amp := 1.0 if si == 0 else rng.randf_range(0.6, 0.85)
		var f0 := rng.randf_range(70.0, 105.0)
		var slap_lp := rng.randf_range(0.10, 0.28)
		var slap_decay := rng.randf_range(30.0, 48.0)
		var nl := 0.0
		var nl2 := 0.0
		var ph := 0.0
		for j in n - off:
			var t := float(j) / SR
			ph += TAU * (f0 * (0.55 + 0.45 * exp(-t * 40.0))) / SR
			var w := rng.randf() * 2.0 - 1.0
			nl += (w - nl) * slap_lp
			nl2 += (w - nl2) * 0.6
			var body := sin(ph) * exp(-t * 26.0) * 0.8
			var slap := nl * exp(-t * slap_decay) * 0.7
			var tick := (w - nl2) * exp(-t * 260.0) * 0.18
			var grit := nl * exp(-t * 13.0) * 0.07 * (0.5 + 0.5 * sin(t * 90.0))
			out[off + j] += (body + slap + tick + grit) * amp * minf(t * 1500.0, 1.0)
	for k2 in n:
		out[k2] *= 0.9
	return out

func _mk_audio() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	# crowd: babble of three formant bands (mouth-like 500 / 1100 / 2500 Hz) with independent slow swells,
	# so it reads as a stand full of people and not as hissing water. Cross-faded into a seamless loop.
	var n := int(SR * 4.0)
	var fade := int(SR * 0.25)
	var buf := PackedFloat32Array()
	buf.resize(n + fade)
	var f_hz: Array[float] = [500.0, 1100.0, 2500.0]
	var f_q: Array[float] = [0.9, 0.7, 0.4]
	var f_amp: Array[float] = [1.0, 0.8, 0.4]
	var f_lo: Array[float] = [0.0, 0.0, 0.0]
	var f_bp: Array[float] = [0.0, 0.0, 0.0]
	var f_env: Array[float] = [0.0, 0.0, 0.0]
	var f_tgt: Array[float] = [0.5, 0.5, 0.5]
	for i in n + fade:
		if i % 2200 == 0:
			for b2 in 3:
				f_tgt[b2] = rng.randf_range(0.25, 1.0)
		var white := rng.randf() * 2.0 - 1.0
		var acc := 0.0
		for b3 in 3:
			f_env[b3] += (f_tgt[b3] - f_env[b3]) * 0.0006
			var fc := 2.0 * sin(PI * f_hz[b3] / SR)
			f_lo[b3] += fc * f_bp[b3]
			var hi := white - f_lo[b3] - f_q[b3] * f_bp[b3]
			f_bp[b3] += fc * hi
			acc += f_bp[b3] * f_env[b3] * f_amp[b3]
		var t := float(i - fade) / SR
		buf[i] = acc * 0.55 * (0.7 + 0.3 * sin(TAU * t / 4.0))
	var crowd := PackedFloat32Array()
	crowd.resize(n)
	for i2 in n:
		crowd[i2] = buf[i2 + fade]
	for j in fade:
		var a2 := float(j) / float(fade)
		crowd[n - fade + j] = buf[n + j] * (1.0 - a2) + buf[j] * a2
	_snd_crowd = _speaker(_wav(crowd, true), crowd_volume)
	# hoofbeats on packed dirt: soft low thud + earth slap + faint hard hoof-wall tick + a little kicked grit.
	# 10 single-hoof and 10 double-hoof variants, each slightly different, played one per hoof strike.
	for v in 10:
		_hoof_singles.append(_wav(_make_hoof(rng, false), false))
		_hoof_doubles.append(_wav(_make_hoof(rng, true), false))
	for pi in 6:
		var hp := AudioStreamPlayer.new()
		hp.stream = _hoof_singles[0]
		add_child(hp)
		_hoof_pool.append(hp)
	# the rest of the field: many muffled thuds at random, as heard from across the track (looped 3 s)
	var fn2 := int(SR * 3.0)
	var field := PackedFloat32Array()
	field.resize(fn2)
	for hi2 in 120:
		var one := _make_hoof(rng, rng.randf() < 0.4)
		var amp := rng.randf_range(0.25, 0.7)
		var st2 := rng.randi() % fn2
		var lpf := 0.0
		for jj in one.size():
			lpf += (one[jj] - lpf) * 0.22
			field[(st2 + jj) % fn2] += lpf * amp * 0.5
	_snd_hooves = _speaker(_wav(field, true), field_volume)
	# starting-gate clang: steel latch release + rattle
	var gn2 := int(SR * 0.5)
	var gate := PackedFloat32Array()
	gate.resize(gn2)
	for i7 in gn2:
		var t8 := float(i7) / SR
		var clang := sin(TAU * 310.0 * t8) * 0.5 + sin(TAU * 740.0 * t8) * 0.3 + sin(TAU * 1480.0 * t8) * 0.15
		var rattle := (rng.randf() * 2.0 - 1.0) * exp(-t8 * 22.0) * 0.35
		gate[i7] = clang * exp(-t8 * 11.0) * minf(t8 * 800.0, 1.0) * 0.5 + rattle
	_snd_gate = _speaker(_wav(gate, false), ui_volume * 0.8)
	# kick: whip crack + rising zap
	var kn := int(SR * 0.24)
	var kick := PackedFloat32Array()
	kick.resize(kn)
	var prev := 0.0
	var phase := 0.0
	for i3 in kn:
		var t3 := float(i3) / SR
		var w := rng.randf() * 2.0 - 1.0
		var hp := w - prev
		prev = w
		phase += TAU * lerpf(520.0, 1650.0, t3 / 0.24) / SR
		kick[i3] = hp * exp(-t3 * 75.0) * 0.55 + sin(phase) * exp(-t3 * 13.0) * 0.35
	_snd_kick = _speaker(_wav(kick, false), ui_volume)
	# miss: falling buzz
	var mn := int(SR * 0.32)
	var miss := PackedFloat32Array()
	miss.resize(mn)
	phase = 0.0
	for i4 in mn:
		var t4 := float(i4) / SR
		phase += TAU * lerpf(170.0, 85.0, t4 / 0.32) / SR
		miss[i4] = (1.0 if sin(phase) > 0.0 else -1.0) * exp(-t4 * 7.0) * 0.28 + sin(phase * 0.5) * exp(-t4 * 6.0) * 0.2
	_snd_miss = _speaker(_wav(miss, false), ui_volume)
	# prompt tick / countdown beep
	var pn := int(SR * 0.09)
	var tick := PackedFloat32Array()
	tick.resize(pn)
	for i5 in pn:
		var t5 := float(i5) / SR
		tick[i5] = sin(TAU * 1180.0 * t5) * exp(-t5 * 42.0) * 0.45
	_snd_prompt = _speaker(_wav(tick, false), ui_volume)
	# start bell
	var bn := int(SR * 1.1)
	var bell := PackedFloat32Array()
	bell.resize(bn)
	for i6 in bn:
		var t6 := float(i6) / SR
		var ring := sin(TAU * 660.0 * t6) * 0.4 + sin(TAU * 1316.0 * t6) * 0.3 + sin(TAU * 1988.0 * t6) * 0.2 + sin(TAU * 2672.0 * t6) * 0.12
		bell[i6] = ring * exp(-t6 * 3.2) * (0.6 + 0.4 * absf(sin(TAU * 9.0 * t6))) * 0.6
	_snd_bell = _speaker(_wav(bell, false), ui_volume)
	# finish fanfare
	var notes: Array[float] = [523.25, 659.25, 783.99, 1046.5]
	var fn := int(SR * 1.15)
	var fan := PackedFloat32Array()
	fan.resize(fn)
	for ni in notes.size():
		var f0: float = notes[ni]
		var st := int(SR * 0.15 * float(ni))
		var ln := int(SR * (0.15 if ni < 3 else 0.7))
		for j3 in ln:
			if st + j3 >= fn:
				break
			var t7 := float(j3) / SR
			var envf := minf(t7 * 60.0, 1.0) * exp(-t7 * (5.0 if ni < 3 else 3.0))
			fan[st + j3] = fan[st + j3] + (sin(TAU * f0 * t7) + 0.3 * sin(TAU * f0 * 2.0 * t7) + 0.15 * sin(TAU * f0 * 3.0 * t7)) * envf * 0.3
	_snd_fanfare = _speaker(_wav(fan, false), ui_volume)
	# camera shutter: two sharp clicks and a low thunk
	var shn := int(SR * 0.24)
	var shut := PackedFloat32Array()
	shut.resize(shn)
	for i8 in shn:
		var t8 := float(i8) / SR
		var v8 := (rng.randf() * 2.0 - 1.0) * exp(-t8 * 230.0) * 0.8
		if t8 > 0.075:
			v8 += (rng.randf() * 2.0 - 1.0) * exp(-(t8 - 0.075) * 170.0) * 0.6
		v8 += sin(TAU * 170.0 * t8) * exp(-t8 * 55.0) * 0.35
		shut[i8] = v8
	_snd_shutter = _speaker(_wav(shut, false), ui_volume)
