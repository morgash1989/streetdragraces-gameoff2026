extends SceneTree
## Vérifie le catalogue de tuiles de route (splines mal placées, voies qui ne se raccordent
## pas entre tuiles d'un même connecteur, sorties qu'aucune tuile ne prend en entrée), puis
## la piste de chaque course de data/levels/.
## Lancer : godot --headless --path . --script res://tools/check_road_tiles.gd

const CATALOG := "res://data/roads/road_tiles.tres"
const LEVELS_DIR := "res://data/levels/"


func _initialize() -> void:
	var problems: PackedStringArray = load(CATALOG).check()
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
