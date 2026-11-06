@tool
class_name RoadTrack
extends Node2D
## Piste posée à la main. Les tuiles sont les enfants de « Tiles » : elles s'empilent
## toutes seules vers le haut à partir de y = 0, dans l'ordre de l'arbre de scène.
## Le départ et l'arrivée sont des RaceLine (start_line.tscn, finish_line.tscn), enfants
## directs de la piste, placées où l'on veut. La distance de la course est l'écart entre les deux.

## Route minimale sous le départ (px), sinon la caméra voit le vide au départ.
const MIN_ROAD_BEHIND_START := 200.0

var _warning_timer := 0.0


func _ready() -> void:
	stack_tiles()
	set_process(Engine.is_editor_hint())


func _process(delta: float) -> void:
	# Éditeur seulement : rempile après un ajout, un réordonnancement ou un changement de length.
	stack_tiles()
	_warning_timer -= delta
	if _warning_timer <= 0.0:
		_warning_timer = 0.5
		update_configuration_warnings()


func _get_configuration_warnings() -> PackedStringArray:
	return get_problems()


## Place chaque tuile sur la précédente.
func stack_tiles() -> void:
	var bottom := 0.0
	for tile in get_tiles():
		if tile.position != Vector2(0.0, bottom):
			tile.position = Vector2(0.0, bottom)
		bottom -= tile.length


## Tuiles du bas vers le haut.
func get_tiles() -> Array[RoadTile]:
	var tiles: Array[RoadTile] = []
	var parent := get_node_or_null(^"Tiles")
	if parent:
		for child in parent.get_children():
			if child is RoadTile:
				tiles.append(child)
	return tiles


func get_line(kind: RaceLine.Kind) -> RaceLine:
	for child in get_children():
		if child is RaceLine and child.kind == kind:
			return child
	return null


## Distance du départ à l'arrivée (m), 0 s'il manque une ligne.
func get_distance_m() -> float:
	var start := get_line(RaceLine.Kind.START)
	var finish := get_line(RaceLine.Kind.FINISH)
	if start == null or finish == null:
		return 0.0
	return (start.position.y - finish.position.y) / Road.PX_PER_M


## Erreurs de construction : affichées dans l'éditeur et par tools/check_road_tiles.gd.
func get_problems() -> PackedStringArray:
	var problems := PackedStringArray()
	var tiles := get_tiles()
	if tiles.is_empty():
		problems.append("Aucune tuile : instancier des scènes de tuiles sous un nœud « Tiles ».")
		return problems
	for i in range(1, tiles.size()):
		if tiles[i - 1].exit != tiles[i].entry:
			problems.append("%s sort en « %s » mais %s entre en « %s »." % [tiles[i - 1].name, tiles[i - 1].exit, tiles[i].name, tiles[i].entry])

	var lines := {}
	for child in get_children():
		if child is RaceLine:
			if lines.has(child.kind):
				problems.append("Plusieurs lignes %s." % _line_label(child.kind))
			lines[child.kind] = child
	for kind in [RaceLine.Kind.START, RaceLine.Kind.FINISH]:
		if not lines.has(kind):
			problems.append("Pas de ligne %s : instancier %s_line.tscn comme enfant direct de la piste." % [_line_label(kind), "start" if kind == RaceLine.Kind.START else "finish"])
	if lines.size() < 2:
		return problems

	var offset: float = get_node(^"Tiles").position.y
	var road_top := offset + tiles[-1].position.y - tiles[-1].length
	var start_y: float = lines[RaceLine.Kind.START].position.y
	var finish_y: float = lines[RaceLine.Kind.FINISH].position.y
	if finish_y >= start_y:
		problems.append("L'arrivée doit être au-dessus du départ.")
	if start_y > offset - MIN_ROAD_BEHIND_START:
		problems.append("Le départ doit être au moins %d px au-dessus du bas de la première tuile, sinon la caméra voit le vide." % MIN_ROAD_BEHIND_START)
	if finish_y < road_top:
		problems.append("L'arrivée est au-dessus de la dernière tuile.")
	return problems


func _line_label(kind: RaceLine.Kind) -> String:
	return "de départ" if kind == RaceLine.Kind.START else "d'arrivée"
