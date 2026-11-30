class_name TrafficCar
extends LaneVehicle
## Véhicule civil. Suit sa voie, dans le sens de celle-ci (montante ou en sens inverse), à sa
## vitesse de croisière, et ralentit derrière un véhicule plus lent ou devant un véhicule qui
## arrive en face (Traffic lui donne `speed_limit`). Poussé hors de sa voie, il y revient.
## Créé et libéré par Traffic.
## Pour un nouveau modèle : dupliquer un civil_N.tscn, changer le visuel sous « Visual »,
## redessiner sa CollisionShape2D et régler sa masse (mass), puis ajouter la scène à la liste
## `cars` du nœud Traffic de race.tscn.

const ACCEL := 3.0  # m/s²
const BRAKE_DECEL := 10.0  # m/s²

## Vitesse de croisière tirée entre ces deux valeurs (km/h).
@export var min_speed_kmh := 30.0
@export var max_speed_kmh := 50.0
## Pareil en sens inverse (voies « Down ») : plus lent, pour laisser le temps d'esquiver.
@export var oncoming_min_speed_kmh := 20.0
@export var oncoming_max_speed_kmh := 35.0
## Teintes possibles du sprite « Visual/body », une tirée au hasard. Vide = couleur de la scène.
@export var body_colors: Array[Color] = []

var cruise_speed := 0.0  ## m/s
## Vitesse à ne pas dépasser, fixée par Traffic selon le véhicule de devant (m/s).
var speed_limit := INF
var crashed := false


## Pose le véhicule sur sa voie, tourné dans le sens de circulation de celle-ci.
func setup(track: Road, start_lane: int, start_distance: float, rng: RandomNumberGenerator) -> void:
	way = track.lane_way(start_lane, -start_distance * Road.PX_PER_M)
	_place(track, start_lane, start_distance)
	if way == RoadTile.Way.DOWN:
		cruise_speed = rng.randf_range(oncoming_min_speed_kmh, oncoming_max_speed_kmh) / 3.6
	else:
		cruise_speed = rng.randf_range(min_speed_kmh, max_speed_kmh) / 3.6
	linear_velocity = Vector2.UP.rotated(rotation) * cruise_speed * Road.PX_PER_M
	_velocity_out = linear_velocity
	var body := get_node_or_null(^"Visual/body") as CanvasItem
	if body and not body_colors.is_empty():
		body.self_modulate = body_colors[rng.randi_range(0, body_colors.size() - 1)]


## Accident : le véhicule est figé tel quel, pour qu'on voie le choc.
func crash() -> void:
	crashed = true
	freeze = true


func _physics_process(_delta: float) -> void:
	if road and not crashed:
		steer = lane_steer()


func _update_speed(step: float) -> void:
	var target := minf(cruise_speed, speed_limit)
	speed = move_toward(speed, target, (ACCEL if target > speed else BRAKE_DECEL) * step)
