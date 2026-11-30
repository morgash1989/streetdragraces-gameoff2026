class_name LevelData
extends Resource
## Une course. Pour en ajouter une : créer un .tres et l'ajouter à GameState.levels.

@export var title := "Course"
@export_multiline var description := ""
## Piste posée à la main (scène dont la racine est une RoadTrack). Sa distance vient de
## l'écart entre ses lignes de départ et d'arrivée.
@export var track: PackedScene
## Voiture adverse. Vide = contre-la-montre.
@export var opponent: CarData
@export_range(0.0, 1.0) var opponent_skill := 0.5
## Contre-la-montre uniquement : temps à battre, en secondes.
@export var target_time := 14.0
## Mise min et max ($). Gagner rend la mise doublée, perdre la fait perdre.
## Ignorées sans adversaire : un contre-la-montre (le tuto) se court sans mise.
@export var min_bet := 100
@export var max_bet := 500
## Pas encore utilisé : la circulation n'existe qu'en course infinie.
@export_range(0.0, 1.0) var traffic_density := 0.0

var _distance_m := -1.0


## Une course se joue sur une mise seulement contre un adversaire.
func has_bet() -> bool:
	return opponent != null


## Distance de la course (m), lue une fois sur la piste.
func get_distance_m() -> float:
	if _distance_m < 0.0 and track:
		var instance: RoadTrack = track.instantiate()
		_distance_m = instance.get_distance_m()
		instance.free()
	return maxf(_distance_m, 0.0)
