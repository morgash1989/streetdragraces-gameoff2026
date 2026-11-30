class_name AIDriver
extends Node
## Pilote IA de la voiture parente. Suit sa voie, à fond. Plus skill est proche de 1, plus
## le départ et les passages de rapport tombent au bon régime.

## Erreur max (tr/min) sur le régime visé quand skill = 0.
const MAX_RPM_ERROR := 1500.0

@export_range(0.0, 1.0) var skill := 0.5

var _launch_rpm := -1.0
var _shift_rpm := -1.0

@onready var car: Car = get_parent()


func _ready() -> void:
	process_physics_priority = -1  # avant la voiture


func _physics_process(_delta: float) -> void:
	if car.data == null:
		return
	if not car.launched:
		if _launch_rpm < 0.0:
			_launch_rpm = _aim(car.data.launch_min_rpm, car.data.launch_max_rpm)
		car.throttle = clampf(inverse_lerp(car.data.idle_rpm, car.data.max_rpm, _launch_rpm), 0.0, 1.0)
		return

	car.throttle = 1.0
	car.steer = car.lane_steer()
	if car.gear >= car.data.gear_count() - 1:
		return
	if _shift_rpm < 0.0:
		_shift_rpm = _aim(car.data.perfect_shift_min_rpm, car.data.perfect_shift_max_rpm)
	if car.rpm >= minf(_shift_rpm, car.data.max_rpm - 200.0):
		car.shift_up()
		_shift_rpm = -1.0


## Régime visé : le centre de la zone, avec une erreur aléatoire qui diminue avec skill.
func _aim(zone_min: float, zone_max: float) -> float:
	var error := randf_range(-1.0, 1.0) * (1.0 - skill) * MAX_RPM_ERROR
	return (zone_min + zone_max) / 2.0 + error
