@tool
class_name RoadTile
extends Node2D
## Tronçon de route. L'origine est au centre du bord bas : la tuile va de y = 0 (entrée)
## à y = -length (sortie). Les voies sont les Path2D enfants de « Lanes », dans n'importe quel
## ordre, tracées du bas vers le haut. Le nombre de voies est fixe dans une tuile :
## pour ouvrir ou fermer une voie, superposer deux splines à un bout.
## Le décor est libre (par convention sous un nœud « Decor »).

## Écart max (px) pour considérer deux voies superposées ou un bord bien raccordé.
const TOLERANCE := 2.0

## Profil du bord bas : cette tuile peut suivre toute tuile dont `exit` porte le même nom.
@export var entry := &"2v"
## Profil du bord haut.
@export var exit := &"2v"
## Hauteur de la tuile en pixels, libre.
@export var length := 720.0
## Chance relative d'être tirée parmi les tuiles compatibles. 0 = jamais.
@export_range(0.0, 10.0, 0.1) var weight := 1.0

var _lanes: Array[PackedVector2Array] = []
var _warning_timer := 0.0


func _ready() -> void:
	set_process(Engine.is_editor_hint())


func _process(delta: float) -> void:
	# Éditeur seulement : les Path2D ne préviennent pas la tuile quand on les modifie.
	_warning_timer -= delta
	if _warning_timer <= 0.0:
		_warning_timer = 0.5
		update_configuration_warnings()


func _get_configuration_warnings() -> PackedStringArray:
	return get_problems()


func lane_count() -> int:
	return _get_lanes().size()


## Position x d'une voie à la hauteur locale y, bornée aux extrémités de la spline.
func lane_x(lane: int, y: float) -> float:
	var lanes := _get_lanes()
	if lanes.is_empty():
		return 0.0
	var points := lanes[clampi(lane, 0, lanes.size() - 1)]
	if y >= points[0].y:
		return points[0].x
	if y <= points[-1].y:
		return points[-1].x
	# Les points montent (y décroissant) : recherche dichotomique du segment qui contient y.
	var lo := 0
	var hi := points.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if points[mid].y > y:
			lo = mid
		else:
			hi = mid
	return lerpf(points[lo].x, points[hi].x, (y - points[lo].y) / (points[hi].y - points[lo].y))


## Positions x distinctes des voies à la hauteur y, triées. Des voies superposées comptent une fois.
func lane_profile(y: float) -> PackedFloat32Array:
	var xs: Array[float] = []
	for i in lane_count():
		xs.append(lane_x(i, y))
	xs.sort()
	var profile := PackedFloat32Array()
	for x in xs:
		if profile.is_empty() or x - profile[-1] > TOLERANCE:
			profile.append(x)
	return profile


## Erreurs de construction : affichées dans l'éditeur et par tools/check_road_tiles.gd.
func get_problems() -> PackedStringArray:
	var problems := PackedStringArray()
	var paths := _lane_paths()
	if paths.is_empty():
		problems.append("Aucune voie : ajouter des Path2D (au moins 2 points) sous un nœud « Lanes ».")
	for path in paths:
		var points := _baked_points(path)
		if absf(points[0].y) > TOLERANCE:
			problems.append("%s commence en y = %.0f au lieu de 0." % [path.name, points[0].y])
		if absf(points[-1].y + length) > TOLERANCE:
			problems.append("%s finit en y = %.0f au lieu de %.0f (length)." % [path.name, points[-1].y, -length])
		for i in range(1, points.size()):
			if points[i].y >= points[i - 1].y:
				problems.append("%s ne monte pas partout : la spline ne doit jamais redescendre ni être horizontale." % path.name)
				break
	return problems


func _get_lanes() -> Array[PackedVector2Array]:
	# Dans l'éditeur les splines changent : on ne garde pas de cache.
	if _lanes.is_empty() or Engine.is_editor_hint():
		_lanes.clear()
		for path in _lane_paths():
			_lanes.append(_baked_points(path))
	return _lanes


func _lane_paths() -> Array[Path2D]:
	var paths: Array[Path2D] = []
	var lanes := get_node_or_null(^"Lanes")
	if lanes:
		for child in lanes.get_children():
			if child is Path2D and child.curve and child.curve.point_count >= 2:
				paths.append(child)
	return paths


## Points de la spline dans le repère de la tuile, du bas vers le haut.
func _baked_points(path: Path2D) -> PackedVector2Array:
	var points := path.transform * path.curve.get_baked_points()
	if points[0].y < points[-1].y:
		points.reverse()
	return points
