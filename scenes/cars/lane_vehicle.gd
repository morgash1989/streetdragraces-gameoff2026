class_name LaneVehicle
extends Node2D
## Véhicule qui avance le long de la route en suivant la spline de sa voie : base de Car
## (voitures de course) et de TrafficCar (circulation). La scène doit avoir :
## - un nœud « Visual », orienté selon la voie ;
## - une Area2D « Visual/Hitbox » avec sa CollisionShape2D : la zone de collision, à dessiner
##   un peu plus petite que le sprite pour qu'un accident se voie toujours à l'écran.

const LANE_CHANGE_SPEED := 450.0  # px/s
const LEAN_ANGLE := 0.15  # rad, inclinaison visuelle pendant un changement de voie

## Taille de la zone de collision dans le repère de la route, sans rotation (px). Sert à la
## circulation pour garder ses distances.
var hitbox_size := Vector2.ZERO
var hitbox_shapes: Array[CollisionShape2D] = []
var road: Road
var speed := 0.0  ## m/s
var distance := 0.0  ## Mètres depuis la ligne de départ.
var lane := 0

## Écart latéral restant pendant un changement de voie (px), résorbé à LANE_CHANGE_SPEED.
var _lane_offset := 0.0
var _tile_id := 0

@onready var _visual: Node2D = $Visual
@onready var hitbox: Area2D = $Visual/Hitbox


func _ready() -> void:
	hitbox_shapes.assign(hitbox.find_children("*", "CollisionShape2D", false))
	for shape in hitbox_shapes:
		var rect := (_visual.transform * hitbox.transform * shape.transform) * shape.shape.get_rect()
		hitbox_size = hitbox_size.max(rect.size)


## Véhicules dont la zone de collision touche la nôtre, à leur position actuelle. On interroge
## l'espace physique directement : get_overlapping_areas() n'est mis à jour qu'aux étapes
## physiques suivantes, et voit le contact 2 frames trop tard.
func get_touching() -> Array[LaneVehicle]:
	var vehicles: Array[LaneVehicle] = []
	var query := PhysicsShapeQueryParameters2D.new()
	query.collide_with_areas = true
	query.collide_with_bodies = false
	query.collision_mask = hitbox.collision_mask
	query.exclude = [hitbox.get_rid()]
	var space := get_world_2d().direct_space_state
	for shape in hitbox_shapes:
		query.shape = shape.shape
		query.transform = shape.global_transform
		for result in space.intersect_shape(query):
			var vehicle := (result.collider as Node).owner as LaneVehicle
			if vehicle and vehicle not in vehicles:
				vehicles.append(vehicle)
	return vehicles


## Pose le véhicule sur une voie, à `start_distance` mètres de la ligne de départ.
func _place(track: Road, start_lane: int, start_distance: float) -> void:
	road = track
	distance = start_distance
	position.y = -distance * Road.PX_PER_M
	lane = mini(start_lane, road.lane_count_at(position.y) - 1)
	position.x = road.lane_x(lane, position.y)
	_tile_id = road.tile_at(position.y).get_instance_id()


## Passe sur la voie voisine (-1 = gauche, +1 = droite). Renvoie false s'il n'y en a pas.
func _switch_lane(direction: int) -> bool:
	var target := road.next_lane(lane, direction, position.y)
	if target == lane:
		return false
	_lane_offset = position.x - road.lane_x(target, position.y)
	lane = target
	return true


## Place le véhicule à `distance` sur la spline de sa voie, plus l'écart d'un changement de voie en cours.
func _follow_lane(delta: float) -> void:
	position.y = -distance * Road.PX_PER_M
	var tile_id := road.tile_at(position.y).get_instance_id()
	if tile_id != _tile_id:
		# Les indices de voie sont propres à chaque tuile : on reprend la voie à la même position.
		lane = road.nearest_lane(position.x - _lane_offset, position.y)
		_tile_id = tile_id
	_lane_offset = move_toward(_lane_offset, 0.0, LANE_CHANGE_SPEED * delta)
	position.x = road.lane_x(lane, position.y) + _lane_offset
	var lean := clampf(-_lane_offset / Road.LANE_WIDTH, -1.0, 1.0) * LEAN_ANGLE
	_visual.rotation = road.lane_heading(lane, position.y) + lean
	# Godot ne transmet la nouvelle position à l'espace physique qu'à la frame suivante : on le
	# fait tout de suite pour que get_touching() voie les véhicules là où ils sont affichés.
	PhysicsServer2D.area_set_transform(hitbox.get_rid(), hitbox.global_transform)
