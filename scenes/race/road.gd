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
## Course infinie : route sous la ligne de départ, route préparée devant la caméra et
## route gardée derrière elle (px).
const ENDLESS_BACK := 720.0
const ENDLESS_AHEAD := 2000.0
const ENDLESS_BEHIND := 800.0
const START_LINE := preload("res://scenes/roads/lines/start_line.tscn")

## Catalogue des tuiles tirées au hasard.
@export var tile_set: RoadTileSet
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


## Pose une piste faite à la main, son départ en y = 0.
func build_track(scene: PackedScene) -> void:
	var track: RoadTrack = scene.instantiate()
	add_child(track)
	track.position.y = -track.get_line(RaceLine.Kind.START).position.y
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
	_extend_to(-ENDLESS_AHEAD)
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
	_extend_to(view_y - ENDLESS_AHEAD)
	# Libère les tuiles entièrement passées sous la caméra.
	while _tiles.size() > 1 and _bottom(_tiles[0]) - _tiles[0].length > view_y + ENDLESS_BEHIND:
		_tiles.pop_front().queue_free()


func lane_count_at(y: float) -> int:
	var tile := tile_at(y)
	return tile.lane_count() if tile else 1


## Position x d'une voie à la hauteur y. Les indices de voie sont propres à chaque tuile.
func lane_x(lane: int, y: float) -> float:
	var tile := tile_at(y)
	return tile.lane_x(lane, y - _bottom(tile)) if tile else 0.0


## Position x de la voie `ahead` px plus loin que y. Comme une voiture, on reprend à chaque
## nouvelle tuile la voie la plus proche : les indices de voie sont propres à chaque tuile.
func lane_x_ahead(lane: int, y: float, ahead: float) -> float:
	var tile := tile_at(y)
	if tile == null:
		return 0.0
	var target_y := y - ahead
	var index := _tiles.find(tile)
	while target_y < _bottom(tile) - tile.length and index + 1 < _tiles.size():
		var x := tile.lane_x(lane, -tile.length)
		index += 1
		tile = _tiles[index]
		lane = 0
		for i in tile.lane_count():
			if absf(tile.lane_x(i, 0.0) - x) < absf(tile.lane_x(lane, 0.0) - x):
				lane = i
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


## Voie dont le centre est le plus proche de x, à la hauteur y.
func nearest_lane(x: float, y: float) -> int:
	var best := 0
	for i in lane_count_at(y):
		if absf(lane_x(i, y) - x) < absf(lane_x(best, y) - x):
			best = i
	return best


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
