extends SceneTree
## Vérifie le catalogue de tuiles de route (splines mal placées ou hors de « Lanes/Up » et
## « Lanes/Down », voies qui ne se raccordent pas entre tuiles d'un même connecteur, sorties
## qu'aucune tuile ne prend en entrée, tuiles de scenes/roads/ oubliées dans le catalogue),
## puis la piste de chaque course de data/levels/.
## Lancer : godot --headless --path . --script res://tools/check_road_tiles.gd

const CATALOG := "res://data/roads/road_tiles.tres"
const TILES_DIR := "res://scenes/roads/"
const LEVELS_DIR := "res://data/levels/"


func _initialize() -> void:
	var catalog: RoadTileSet = load(CATALOG)
	var problems: PackedStringArray = catalog.check()
	var listed := {}
	for scene in catalog.tiles:
		listed[scene.resource_path] = true
	for path in _scenes_in(TILES_DIR):
		if listed.has(path):
			continue
		var node := (load(path) as PackedScene).instantiate()
		if node is RoadTile:
			problems.append("%s n'est pas dans le catalogue %s." % [path, CATALOG.get_file()])
		node.free()
	for file in ResourceLoader.list_directory(LEVELS_DIR):
		if not file.ends_with(".tres"):
			continue
		var level: Resource = load(LEVELS_DIR + file)
		if level.track == null:
			problems.append("%s : pas de piste." % file)
			continue
		var track: Node = level.track.instantiate()
		for problem in track.get_problems():
			problems.append("%s (%s) : %s" % [file, level.track.resource_path.get_file(), problem])
		print("%s : %.1f m" % [file, track.get_distance_m()])
		track.free()
	for problem in problems:
		printerr(problem)
	print("%d problème(s)." % problems.size())
	quit(1 if problems.size() > 0 else 0)


## Scènes .tscn du dossier et de ses sous-dossiers.
func _scenes_in(dir: String) -> PackedStringArray:
	var found := PackedStringArray()
	for entry in ResourceLoader.list_directory(dir):
		if entry.ends_with("/"):
			found.append_array(_scenes_in(dir + entry))
		elif entry.ends_with(".tscn"):
			found.append(dir + entry)
	return found
