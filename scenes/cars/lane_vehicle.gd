class_name LaneVehicle
extends RigidBody2D
## Véhicule vu de dessus, déplacé par le moteur physique : base de Car (voitures de course) et
## de TrafficCar (circulation). L'avant pointe vers les y négatifs (rotation 0 = vers le haut).
## À chaque étape physique :
## - la sous-classe donne la nouvelle vitesse d'avancée (_update_speed : moteur, régulateur…) ;
## - l'adhérence freine le glissement latéral, jusqu'à `grip` : un choc plus fort pousse la
##   voiture de côté ou la fait partir en travers ;
## - `steer` (-1..1) fait tourner la voiture, d'autant moins vite qu'elle roule vite.
## Les voies ne guident plus la voiture : lane_steer() donne le braquage pour suivre la sienne
## (adversaire, circulation). Le joueur braque librement.
## La scène doit avoir une ou plusieurs CollisionShape2D enfants directs (la carrosserie),
## un peu plus petites que le sprite pour qu'un choc se voie toujours à l'écran.

## Émis après une étape physique où un contact a changé la vitesse de plus de IMPACT_MIN.
## delta_v : variation de vitesse due au choc (m/s). Il faut contact_monitor sur le corps.
signal impact(other: Node, delta_v: float)

const IMPACT_MIN := 1.0  # m/s
## Sous cette vitesse (m/s), le braquage perd de son effet : on ne tourne pas sur place.
const STEER_FULL_SPEED := 8.0
## Au-dessus, le braquage diminue : rotation divisée par 1 + vitesse / STEER_FALLOFF_SPEED.
const STEER_FALLOFF_SPEED := 30.0
## Vitesse à laquelle la rotation rejoint celle voulue par le braquage (rad/s²). Après un
## choc qui fait tourner la voiture, c'est ce qui la stabilise.
const STEER_RESPONSE := 10.0
## Suivi de voie : point visé sur la voie, à au moins LANE_LOOKAHEAD_MIN px ou à
## LANE_LOOKAHEAD_TIME s de route devant, et gain du braquage selon l'écart d'angle (par rad).
const LANE_LOOKAHEAD_MIN := 200.0
const LANE_LOOKAHEAD_TIME := 0.5
const LANE_STEER_GAIN := 3.0

## Décélération latérale max que les pneus encaissent (m/s²).
@export var grip := 20.0
## Vitesse de rotation à plein braquage, à basse vitesse (rad/s).
@export var steer_rate := 1.6

var road: Road
## Voies suivies. ANY (pilotes) : toutes les voies, en montant. UP / DOWN (circulation) :
## seulement celles de ce sens ; DOWN roule vers le bas, en sens inverse de la course.
var way := RoadTile.Way.ANY
## Braquage, rempli par le pilote : -1 = gauche, +1 = droite.
var steer := 0.0
var speed := 0.0  ## Vitesse d'avancée (m/s), négative en marche arrière.
var distance := 0.0  ## Avancée depuis la ligne de départ (m), le long de la route.
## Voie la plus proche, mise à jour à chaque étape. Les indices sont propres à chaque tuile.
var lane := 0
## Taille de la carrosserie sans rotation (px). Sert à la circulation pour garder ses distances.
var hitbox_size := Vector2.ZERO
var hitbox_shapes: Array[CollisionShape2D] = []

## Vitesse laissée au moteur physique à la dernière étape : l'écart avec celle qu'il rend
## mesure les chocs.
var _velocity_out := Vector2.ZERO


func _ready() -> void:
	# Vue de dessus : pas de gravité. Pas d'amortissement non plus, les vitesses sont gérées ici.
	gravity_scale = 0.0
	linear_damp_mode = DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp_mode = DAMP_MODE_REPLACE
	angular_damp = 0.0
	can_sleep = false
	contact_monitor = true
	max_contacts_reported = 4
	hitbox_shapes.assign(find_children("*", "CollisionShape2D", false))
	for shape in hitbox_shapes:
		hitbox_size = hitbox_size.max((shape.transform * shape.shape.get_rect()).size)


## Braquage (-1..1) pour suivre sa voie : vise un point de la voie un peu plus loin, dans
## son sens de marche.
func lane_steer() -> float:
	var ahead := maxf(LANE_LOOKAHEAD_MIN, absf(speed) * Road.PX_PER_M * LANE_LOOKAHEAD_TIME) * up_sign()
	var target_x := road.lane_x_ahead(lane, position.y, ahead)
	var wanted := Vector2.UP.angle_to(Vector2(target_x - position.x, -ahead))
	return clampf(angle_difference(rotation, wanted) * LANE_STEER_GAIN, -1.0, 1.0)


## +1 si le véhicule roule vers le haut (y négatifs), -1 s'il roule en sens inverse.
func up_sign() -> float:
	return -1.0 if way == RoadTile.Way.DOWN else 1.0


## Pose le véhicule à l'arrêt sur une voie, à `start_distance` mètres de la ligne de départ,
## dans l'axe de la voie et tourné dans son sens de marche.
func _place(track: Road, start_lane: int, start_distance: float) -> void:
	road = track
	distance = start_distance
	var y := -distance * Road.PX_PER_M
	lane = mini(start_lane, road.lane_count_at(y) - 1)
	position = Vector2(road.lane_x(lane, y), y)
	rotation = road.lane_heading(lane, y) + (PI if way == RoadTile.Way.DOWN else 0.0)
	linear_velocity = Vector2.ZERO
	angular_velocity = 0.0
	_velocity_out = Vector2.ZERO


## À remplacer : nouvelle valeur de `speed` (m/s) après `step` secondes. `speed` contient la
## vitesse d'avancée actuelle, chocs compris.
func _update_speed(_step: float) -> void:
	pass


func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	if road == null:
		return
	if state.get_contact_count() > 0:
		var delta_v := (state.linear_velocity - _velocity_out).length() / Road.PX_PER_M
		if delta_v > IMPACT_MIN:
			for i in state.get_contact_count():
				impact.emit(state.get_contact_collider_object(i), delta_v)

	var forward := -state.transform.y.normalized()
	var right := state.transform.x.normalized()
	speed = state.linear_velocity.dot(forward) / Road.PX_PER_M
	var slide := state.linear_velocity.dot(right) / Road.PX_PER_M
	distance = -state.transform.origin.y / Road.PX_PER_M
	lane = road.nearest_lane(state.transform.origin.x, state.transform.origin.y, way)

	_update_speed(state.step)
	slide = move_toward(slide, 0.0, grip * state.step)
	state.linear_velocity = (forward * speed + right * slide) * Road.PX_PER_M
	_velocity_out = state.linear_velocity

	var turn := steer * steer_rate * clampf(absf(speed) / STEER_FULL_SPEED, 0.0, 1.0) * signf(speed)
	turn /= 1.0 + absf(speed) / STEER_FALLOFF_SPEED
	state.angular_velocity = move_toward(state.angular_velocity, turn, STEER_RESPONSE * state.step)
