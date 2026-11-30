class_name CarData
extends Resource
## Caractéristiques d'une voiture. Modèle arcade : chaque rapport a une vitesse max,
## et le régime moteur est proportionnel à la vitesse dans le rapport engagé.

@export var display_name := "Voiture"
@export var color := Color(0.85, 0.2, 0.15)
## Masse (kg) du corps physique. Plus lourd accélère moins (Car.REFERENCE_MASS) mais se fait
## moins bousculer dans les chocs.
@export var mass := 1200.0

@export_group("Moteur")
@export var idle_rpm := 900.0
@export var max_rpm := 7500.0
## Accélération en 1ère au pic de couple (m/s²).
@export var engine_accel := 11.0
## Couple selon le régime (x : régime / max_rpm, y : multiplicateur 0-1).
@export var torque_curve: Curve
## Résistance de l'air : décélération = drag * vitesse² (vitesse en m/s).
@export var drag := 0.00025

@export_group("Boîte de vitesses")
## Vitesse max de chaque rapport en km/h. Une entrée par rapport.
@export var gear_top_speeds_kmh := PackedFloat32Array([65.0, 105.0, 145.0, 185.0, 225.0])
@export var perfect_shift_min_rpm := 6300.0
@export var perfect_shift_max_rpm := 7100.0
@export var launch_min_rpm := 4000.0
@export var launch_max_rpm := 5200.0


func gear_count() -> int:
	return gear_top_speeds_kmh.size()


## Vitesse max du rapport, en m/s.
func top_speed(gear: int) -> float:
	return gear_top_speeds_kmh[gear] / 3.6


## Démultiplication relative : 1.0 en 1ère, de plus en plus faible ensuite.
func gear_factor(gear: int) -> float:
	return gear_top_speeds_kmh[0] / gear_top_speeds_kmh[gear]


func torque_at(rpm: float) -> float:
	if torque_curve == null:
		return 1.0
	return torque_curve.sample_baked(rpm / max_rpm)
