class_name EndlessScore
extends Node
## Score de la course infinie : chaque mètre parcouru rapporte des points, multipliés par la
## vitesse du moment. 1 km à 100 km/h rapporte donc plus que 1 km à 30 km/h.
## À la fin, les points sont convertis en argent ; un accident en retire une partie.

## Vitesse qui donne un multiplicateur de 1 (km/h). Le multiplicateur est proportionnel à la vitesse.
@export var reference_speed_kmh := 100.0
## Points par mètre parcouru, avant multiplicateur.
@export var points_per_m := 1.0
## Argent gagné par point.
@export var money_per_point := 0.1
## Part des gains perdue en cas d'accident.
@export_range(0.0, 1.0) var crash_penalty := 0.5

var points := 0.0
var multiplier := 0.0


## À appeler à chaque frame avec les mètres parcourus depuis la précédente.
func add_distance(meters: float, speed: float) -> void:
	multiplier = speed * 3.6 / reference_speed_kmh
	points += meters * points_per_m * multiplier


func earnings(crashed: bool) -> int:
	var money := points * money_per_point
	if crashed:
		money *= 1.0 - crash_penalty
	return floori(money)
