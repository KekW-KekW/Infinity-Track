extends "res://scripts/zone_enemy_base.gd"
## Cryo Car enemies (cryo_car_1). Original sub-zero machines. Element tag comes from the car (`cryo_*_element`, default Water):
##   CRYO_TICK         -- small, fast frosted scuttler.
##   GLACIER_DRONE     -- hovering ice-block drone that drifts in and rams in bursts.
##   PERMAFROST_HOUND  -- heavy ice-plated hound that lunges.
## Optional models (front +Z, feet at y=0): res://assets/enemies/cryo_tick.glb, glacier_drone.glb, permafrost_hound.glb

enum Kind { CRYO_TICK, GLACIER_DRONE, PERMAFROST_HOUND }
var kind: int = Kind.CRYO_TICK

func _configure() -> void:
	spark_color = Color(0.6, 1.9, 2.4)
	match kind:
		Kind.CRYO_TICK:
			model_path = "res://assets/enemies/cryo_tick.glb"
			model_height = 0.6
			contact_damage = 6.0
			_hit_offset = Vector3(0.0, 0.35, 0.0)
			touch_radius = 0.9
		Kind.GLACIER_DRONE:
			model_path = "res://assets/enemies/glacier_drone.glb"
			model_height = 1.0
			contact_damage = 10.0
			hover_height = 1.4
			hover_bob = 0.25
			lunge_period = 3.0
			lunge_len = 0.5
			lunge_mult = 3.0
			_hit_offset = Vector3(0.0, 0.5, 0.0)
		Kind.PERMAFROST_HOUND:
			model_path = "res://assets/enemies/permafrost_hound.glb"
			model_height = 1.1
			contact_damage = 12.0
			lunge_period = 2.4
			lunge_len = 0.45
			lunge_mult = 2.6
			_hit_offset = Vector3(0.0, 0.6, 0.0)

func _build_placeholder() -> void:
	var ice := _mat(Color(0.55, 0.8, 0.95), 0.2, 0.1, Color(0.2, 0.8, 1.6), 0.5)
	var steel := _mat(Color(0.72, 0.82, 0.9), 0.5, 0.6)
	var core := _mat(Color(0.3, 0.9, 1.0), 0.3, 0.0, Color(0.4, 1.6, 2.4), 1.8)
	match kind:
		Kind.CRYO_TICK:
			_sphere(_rig, 0.32, ice, Vector3(0.0, 0.34, 0.0), 0.8)
			_box(_rig, Vector3(0.2, 0.12, 0.2), core, Vector3(0.0, 0.5, 0.15))
			for side in [-1.0, 1.0]:
				var s: float = side
				for k in 3:
					_box(_rig, Vector3(0.25, 0.05, 0.05), steel, Vector3(0.3 * s, 0.2, -0.15 + 0.15 * k))
		Kind.GLACIER_DRONE:
			_box(_rig, Vector3(0.8, 0.7, 0.8), ice, Vector3(0.0, 0.5, 0.0))
			_sphere(_rig, 0.2, core, Vector3(0.0, 0.5, 0.42))
			for side in [-1.0, 1.0]:
				var s2: float = side
				_box(_rig, Vector3(0.5, 0.06, 0.25), steel, Vector3(0.65 * s2, 0.55, 0.0))
		Kind.PERMAFROST_HOUND:
			_box(_rig, Vector3(0.8, 0.6, 1.4), steel, Vector3(0.0, 0.7, 0.0))
			_box(_rig, Vector3(0.6, 0.15, 1.0), ice, Vector3(0.0, 1.05, 0.0))
			_box(_rig, Vector3(0.5, 0.45, 0.6), ice, Vector3(0.0, 0.85, 0.85))
			_box(_rig, Vector3(0.28, 0.08, 0.06), core, Vector3(0.0, 0.92, 1.17))
			for side in [-1.0, 1.0]:
				var s3: float = side
				for k in 2:
					_box(_rig, Vector3(0.18, 0.5, 0.18), steel, Vector3(0.3 * s3, 0.25, -0.45 + 0.9 * k))
