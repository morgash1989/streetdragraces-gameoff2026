class_name Traffic
extends Node2D
## Circulation civile. Fait apparaître des TrafficCar sur la route devant la caméra, hors de
## l'écran, les fait ralentir derrière un véhicule plus lent (joueur compris) et libère celles
## restées loin derrière ou parties loin devant. Inactif tant que start() n'est pas appelé.
## Doit rester à l'origine, comme la route : les véhicules utilisent ses coordonnées.

## Hauteur au-dessus du centre de la caméra où apparaissent les véhicules (px).
const SPAWN_AHEAD := 1100.0
## Au-delà, un véhicule est libéré (px, depuis le centre de la caméra).
const DESPAWN_BEHIND := 900.0
const DESPAWN_AHEAD := 1900.0
## Écart visé entre l'arrière d'un véhicule et l'avant de celui qui le suit (m).
const SAFE_GAP_M := 3.0
## Vitesse de rapprochement en plus par mètre d'écart au-delà de SAFE_GAP_M (m/s par m).
const CLOSING_RATE := 0.5
## Sous SAFE_GAP_M (par exemple à côté d'un véhicule sur la voie qu'on rejoint), vitesse en
## moins par mètre manquant : il faut vite reculer avant que les voies se rejoignent.
const BACK_OFF_RATE := 4.0
## Distance à laquelle un véhicule regarde où va sa voie (px).
const LOOKAHEAD := 900.0
## Pas d'apparition si un véhicule est déjà sur la voie à moins de cette distance (px).
const SPAWN_CLEARANCE := 400.0

## Modèles de véhicules (scènes dont la racine est une TrafficCar), tirés au hasard.
@export var cars: Array[PackedScene] = []
## Distance moyenne parcourue par la caméra entre deux apparitions (m).
@export var spacing_m := 40.0

var _road: Road
var _player: LaneVehicle
var _cars: Array[TrafficCar] = []
var _rng := RandomNumberGenerator.new()
## Prochaine hauteur d'apparition : la caméra doit y arriver avant le prochain véhicule.
var _next_spawn_y := INF
var _active := false


func start(road: Road, player: LaneVehicle) -> void:
	_road = road
	_player = player
	_rng.randomize()
	_active = not cars.is_empty()


func get_cars() -> Array[TrafficCar]:
	return _cars


## Véhicule civil dont la zone de collision touche celle de `vehicle`, ou null.
func hit(vehicle: LaneVehicle) -> TrafficCar:
	for other in vehicle.get_touching():
		if other is TrafficCar:
			return other
	return null


func _physics_process(_delta: float) -> void:
	if not _active:
		return
	var camera := get_viewport().get_camera_2d()
	if camera == null:
		return
	var view_y := to_local(camera.global_position).y
	_spawn(view_y - SPAWN_AHEAD)
	for car in _cars.duplicate():
		if car.position.y > view_y + DESPAWN_BEHIND or car.position.y < view_y - DESPAWN_AHEAD:
			_cars.erase(car)
			car.queue_free()
	for car in _cars:
		car.speed_limit = _speed_limit(car)


func _spawn(y: float) -> void:
	if y > _next_spawn_y:
		return
	_next_spawn_y = y - spacing_m * Road.PX_PER_M * _rng.randf_range(0.5, 1.5)
	var lanes := range(_road.lane_count_at(y))
	lanes.shuffle()
	for lane: int in lanes:
		if _lane_is_free(_road.lane_x(lane, y), y):
			var car: TrafficCar = cars[_rng.randi_range(0, cars.size() - 1)].instantiate()
			add_child(car)
			car.setup(_road, lane, -y / Road.PX_PER_M, _rng)
			_cars.append(car)
			return


func _lane_is_free(x: float, y: float) -> bool:
	for car in _cars:
		if absf(car.position.x - x) < Road.LANE_WIDTH / 2.0 and absf(car.position.y - y) < SPAWN_CLEARANCE:
			return false
	return true


## Vitesse max de `car` pour ne pas rentrer dans un véhicule devant lui (son centre plus
## avancé) : sur sa voie, assez près sur le côté pour le toucher, sur la voie qu'il va
## rejoindre ou en train de se rabattre sur la sienne. Les voies sont regardées LOOKAHEAD
## plus loin pour voir venir celles qui se referment. À hauteur égale, celui de derrière
## recule ; deux véhicules ne s'attendent donc jamais l'un l'autre.
func _speed_limit(car: TrafficCar) -> float:
	var ahead: LaneVehicle = null
	var gap := INF
	var x_later := _x_later(car)
	for other: LaneVehicle in _cars + [_player]:
		if other == car or other.position.y >= car.position.y:
			continue
		var touching := absf(other.position.x - car.position.x) < (car.hitbox_size.x + other.hitbox_size.x) / 2.0
		var joining := _same_x(other.position.x, x_later)
		var cutting_in := _same_x(_x_later(other), car.position.x)
		if not touching and not joining and not cutting_in:
			continue
		var other_gap := (car.position.y - car.hitbox_size.y / 2.0) - (other.position.y + other.hitbox_size.y / 2.0)
		if other_gap < gap:
			ahead = other
			gap = other_gap
	if ahead == null:
		return INF
	var margin := gap / Road.PX_PER_M - SAFE_GAP_M
	return maxf(ahead.speed + margin * (CLOSING_RATE if margin > 0.0 else BACK_OFF_RATE), 0.0)


## Position x de la voie du véhicule un peu plus loin devant lui.
func _x_later(vehicle: LaneVehicle) -> float:
	return _road.lane_x_ahead(vehicle.lane, vehicle.position.y, LOOKAHEAD)


## Vrai si les deux positions x sont sur la même voie.
func _same_x(a: float, b: float) -> bool:
	return absf(a - b) < Road.LANE_WIDTH / 2.0
