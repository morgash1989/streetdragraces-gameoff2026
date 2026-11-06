class_name TrafficCar
extends LaneVehicle
## Véhicule civil. Roule à sa vitesse de croisière sur sa voie et ralentit derrière un
## véhicule plus lent (Traffic lui donne `speed_limit`). Créé et libéré par Traffic.
## Pour un nouveau modèle : dupliquer traffic_car.tscn, changer le visuel sous « Visual »
## et la forme de « Visual/Hitbox », puis ajouter la scène à la liste `cars` du nœud Traffic de race.tscn.

const ACCEL := 3.0  # m/s²
const BRAKE_DECEL := 10.0  # m/s²

## Vitesse de croisière tirée entre ces deux valeurs (km/h).
@export var min_speed_kmh := 30.0
@export var max_speed_kmh := 50.0
## Teintes possibles du sprite « Visual/body », une tirée au hasard. Vide = couleur de la scène.
@export var body_colors: Array[Color] = []

var cruise_speed := 0.0  ## m/s
## Vitesse à ne pas dépasser, fixée par Traffic selon le véhicule de devant (m/s).
var speed_limit := INF
var crashed := false


func setup(track: Road, start_lane: int, start_distance: float, rng: RandomNumberGenerator) -> void:
	_place(track, start_lane, start_distance)
	cruise_speed = rng.randf_range(min_speed_kmh, max_speed_kmh) / 3.6
	speed = cruise_speed
	var body := get_node_or_null(^"Visual/body") as CanvasItem
	if body and not body_colors.is_empty():
		body.self_modulate = body_colors[rng.randi_range(0, body_colors.size() - 1)]


func crash() -> void:
	crashed = true
	speed = 0.0


func _physics_process(delta: float) -> void:
	if road == null or crashed:
		return
	var target := minf(cruise_speed, speed_limit)
	speed = move_toward(speed, target, (ACCEL if target > speed else BRAKE_DECEL) * delta)
	distance += speed * delta
	_follow_lane(delta)
