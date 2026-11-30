class_name Road
extends Node2D
## Route faite de tuiles (RoadTile), du bas vers le haut. Deux façons de la construire :
## - build_track() : piste posée à la main (RoadTrack), prolongée au hasard après sa dernière
##   tuile le temps que les voitures freinent ;
## - build_endless() : tuiles tirées au hasard au fil de la course, sans arrivée.
## Une tuile tirée au hasard entre toujours par le connecteur de sortie de la précédente.
## La ligne de départ est en y = 0, on avance vers les y négatifs.

const PX_PER_M := 40
const LANE_WIDTH := 128
## Route construite après l'arrivée (m), le temps que les voitures freinent.
const FRONT_MARGIN_M := 250.0
## Course infinie : route sous la ligne de départ (px).
const ENDLESS_BACK := 720.0
## Course infinie : route préparée au-dessus du haut de l'écran, et gardée sous le bas de
## l'écran (px). Le haut et le bas suivent le zoom de la caméra (visible_half_height()).
## ENDLESS_AHEAD doit rester plus grand que Traffic.DESPAWN_AHEAD : la circulation roule
## sur des tuiles déjà posées.
const ENDLESS_AHEAD := 1700.0
const ENDLESS_BEHIND := 500.0
const START_LINE := preload("res://scenes/roads/lines/start_line.tscn")

## Catalogue des tuiles tirées au hasard.
@export var tile_set: RoadTileSet
## Murs invisibles de chaque côté (px depuis l'axe de la route), pour ne pas sortir de l'écran.
## Les tuiles peuvent avoir leurs propres murs (StaticBody2D) en plus.
@export var edge_x := 640.0
## Distance de la course (m). INF en course infinie.
var finish_distance := INF

## Du bas vers le haut : celles de la piste, puis celles tirées au hasard.
var _tiles: Array[RoadTile] = []
var _rng := RandomNumberGenerator.new()
var _endless := false
## Connecteur par lequel la prochaine tuile tirée doit entrer, et haut de la route actuelle.
var _connector := &""
var _top := 0.0
## Sous la piste, pour que ses lignes de départ et d'arrivée passent par-dessus.
var _generated := Node2D.new()


func _ready() -> void:
	_rng.randomize()
	add_child(_generated)
	var edges := StaticBody2D.new()
	edges.name = "Edges"
	for side in [-1.0, 1.0]:
		var wall := WorldBoundaryShape2D.new()
		wall.normal = Vector2(-side, 0.0)
		wall.distance = -edge_x
		var shape := CollisionShape2D.new()
		shape.shape = wall
		edges.add_child(shape)
	add_child(edges)


## Pose une piste faite à la main, son départ en y = 0.
func build_track(scene: PackedScene) -> void:
	var track: RoadTrack = scene.instantiate()
	# Placée avant d'entrer dans l'arbre : les corps physiques des tuiles (obstacles) gardent
	# la position qu'ils ont à leur arrivée dans la simulation.
	track.stack_tiles()
	track.position.y = -track.get_line(RaceLine.Kind.START).position.y
	add_child(track)
	finish_distance = track.get_distance_m()
	_tiles.assign(track.get_tiles())
	var last := _tiles[-1]
	_top = _bottom(last) - last.length
	_connector = last.exit
	_extend_to(-(finish_distance + FRONT_MARGIN_M) * PX_PER_M)


## Route infinie qui commence par le connecteur `start`.
func build_endless(start: StringName) -> void:
	_endless = true
	_connector = start
	_top = ENDLESS_BACK
	_extend_to(-ENDLESS_AHEAD)  # assez pour la ligne de départ ; _process() complète
	var line: RaceLine = START_LINE.instantiate()
	var left := INF
	var right := -INF
	for i in lane_count_at(0.0):
		left = minf(left, lane_x(i, 0.0) - LANE_WIDTH / 2.0)
		right = maxf(right, lane_x(i, 0.0) + LANE_WIDTH / 2.0)
	line.width = right - left
	line.position.x = (left + right) / 2.0
	add_child(line)


func _process(_delta: float) -> void:
	if not _endless:
		return
	var camera := get_viewport().get_camera_2d()
	if camera == null:
		return
	var view_y := to_local(camera.global_position).y
	var half := visible_half_height(camera)
	_extend_to(view_y - half - ENDLESS_AHEAD)
	# Libère les tuiles entièrement passées sous l'écran.
	while _tiles.size() > 1 and _bottom(_tiles[0]) - _tiles[0].length > view_y + half + ENDLESS_BEHIND:
		_tiles.pop_front().queue_free()


## Demi-hauteur du monde visible à l'écran (px), selon le zoom de la caméra.
static func visible_half_height(camera: Camera2D) -> float:
	return camera.get_viewport_rect().size.y / (2.0 * camera.zoom.y)


func lane_count_at(y: float) -> int:
	var tile := tile_at(y)
	return tile.lane_count() if tile else 1


## Position x d'une voie à la hauteur y. Les indices de voie sont propres à chaque tuile.
func lane_x(lane: int, y: float) -> float:
	var tile := tile_at(y)
	return tile.lane_x(lane, y - _bottom(tile)) if tile else 0.0


## Sens de circulation d'une voie à la hauteur y.
func lane_way(lane: int, y: float) -> RoadTile.Way:
	var tile := tile_at(y)
	return tile.lane_way(lane) if tile else RoadTile.Way.UP


## Position x de la voie `ahead` px plus loin que y : vers le haut si `ahead` > 0, vers le bas
## s'il est négatif. Comme une voiture, on reprend à chaque nouvelle tuile la voie la plus
## proche, du même sens : les indices de voie sont propres à chaque tuile.
func lane_x_ahead(lane: int, y: float, ahead: float) -> float:
	var tile := tile_at(y)
	if tile == null:
		return 0.0
	var way := tile.lane_way(lane)
	var target_y := y - ahead
	var index := _tiles.find(tile)
	while true:
		var leave_y: float  # bord quitté, dans le repère de la tuile actuelle
		var next := index
		if target_y < _bottom(tile) - tile.length and index + 1 < _tiles.size():
			leave_y = -tile.length
			next = index + 1
		elif target_y > _bottom(tile) and index > 0:
			leave_y = 0.0
			next = index - 1
		else:
			break
		var x := tile.lane_x(lane, leave_y)
		var enter_y := 0.0 if next > index else -_tiles[next].length
		index = next
		tile = _tiles[index]
		lane = tile.closest_lane(x, enter_y, way)
	return tile.lane_x(lane, target_y - _bottom(tile))


## Angle de la voie par rapport à la verticale (rad), pour orienter les voitures.
func lane_heading(lane: int, y: float) -> float:
	var tile := tile_at(y)
	if tile == null:
		return 0.0
	var local_y := y - _bottom(tile)
	return atan2(tile.lane_x(lane, local_y - 8.0) - tile.lane_x(lane, local_y + 8.0), 16.0)


## Tuile qui contient y (la plus proche si y est hors de la route), null s'il n'y en a pas.
func tile_at(y: float) -> RoadTile:
	for tile in _tiles:
		if y > _bottom(tile) - tile.length:
			return tile
	return _tiles[-1] if _tiles.size() > 0 else null


## Voie de sens `way` dont le centre est le plus proche de x, à la hauteur y (tous sens
## confondus s'il n'y en a aucune dans ce sens).
func nearest_lane(x: float, y: float, way := RoadTile.Way.ANY) -> int:
	var tile := tile_at(y)
	return tile.closest_lane(x, y - _bottom(tile), way) if tile else 0


## Voie la plus proche dans la direction donnée (-1 = gauche, +1 = droite), en ignorant les
## voies superposées à la hauteur y. L'ordre des voies dans la tuile ne compte pas.
## Renvoie `lane` s'il n'y en a pas.
func next_lane(lane: int, direction: int, y: float) -> int:
	var x := lane_x(lane, y)
	var best := lane
	var best_gap := INF
	for i in lane_count_at(y):
		var gap := (lane_x(i, y) - x) * direction
		if gap > LANE_WIDTH / 2.0 and gap < best_gap:
			best = i
			best_gap = gap
	return best


## Bas de la tuile, dans le repère de la route.
func _bottom(tile: RoadTile) -> float:
	return to_local(tile.global_position).y


## Ajoute des tuiles tirées au hasard jusqu'à ce que la route monte au-dessus de y.
func _extend_to(y: float) -> void:
	while _top > y:
		var scene := tile_set.pick(_connector, _rng)
		if scene == null:
			push_error("Road : aucune tuile n'entre par « %s »." % _connector)
			_top = -INF  # inutile de retenter à chaque frame
			return
		var tile: RoadTile = scene.instantiate()
		tile.position.y = _top
		_generated.add_child(tile)
		_tiles.append(tile)
		_top -= tile.length
		_connector = tile.exit
