extends SceneTree
## Régénère les tuiles de la piste de chaque course de data/levels/ avec les règles de la course
## infinie : première tuile entrée par START_CONNECTOR, puis chaque tuile tirée au hasard dans
## le catalogue (selon les poids) parmi celles qui entrent par la sortie de la précédente.
## Chaque piste garde son uid, son nom et sa distance. Comme en course infinie, il y a
## Road.ENDLESS_BACK px de route sous la ligne de départ. Les lignes couvrent toutes les voies
## à leur hauteur.
## Lancer : godot --headless --path . --script res://tools/generate_tracks.gd [-- graine]
## Sans graine, le tirage change à chaque lancement ; la graine utilisée est affichée.
## Ensuite : vérifier avec tools/check_road_tiles.gd.

const CATALOG := "res://data/roads/road_tiles.tres"
const LEVELS_DIR := "res://data/levels/"
## Même connecteur que la première tuile de la course infinie (race.gd, ENDLESS_START).
const START_CONNECTOR := &"2v"
const TRACK_SCRIPT := "res://scenes/roads/road_track.gd"
const START_LINE := "res://scenes/roads/lines/start_line.tscn"
const FINISH_LINE := "res://scenes/roads/lines/finish_line.tscn"


func _initialize() -> void:
	var rng := RandomNumberGenerator.new()
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and args[0].is_valid_int():
		rng.seed = args[0].to_int()
	else:
		rng.randomize()
	print("Graine : %d" % rng.seed)
	var catalog: RoadTileSet = load(CATALOG)
	var done := {}
	for file in ResourceLoader.list_directory(LEVELS_DIR):
		if not file.ends_with(".tres"):
			continue
		var level: LevelData = load(LEVELS_DIR + file)
		if level.track == null or done.has(level.track.resource_path):
			continue
		done[level.track.resource_path] = true
		var error := _regenerate(level.track, catalog, rng)
		if error.is_empty():
			print("%s : %s régénérée." % [file, level.track.resource_path.get_file()])
		else:
			printerr("%s : %s" % [file, error])
	quit()


func _regenerate(scene: PackedScene, catalog: RoadTileSet, rng: RandomNumberGenerator) -> String:
	var old: RoadTrack = scene.instantiate()
	var distance_m := old.get_distance_m()
	var root_name := old.name
	old.free()
	if distance_m <= 0.0:
		return "piste sans départ ni arrivée, laissée telle quelle."

	var start_y := -Road.ENDLESS_BACK
	var finish_y := start_y - distance_m * Road.PX_PER_M
	# Tirage : comme Road._extend_to(), jusqu'à ce que la route monte au-dessus de l'arrivée.
	var picks: Array[PackedScene] = []
	var bottoms: Array[float] = []
	var tiles: Array[RoadTile] = []
	var connector := START_CONNECTOR
	var top := 0.0
	while top > finish_y:
		var tile_scene := catalog.pick(connector, rng)
		if tile_scene == null:
			for tile in tiles:
				tile.free()
			return "aucune tuile n'entre par « %s »." % connector
		var tile: RoadTile = tile_scene.instantiate()
		picks.append(tile_scene)
		bottoms.append(top)
		tiles.append(tile)
		top -= tile.length
		connector = tile.exit

	var text := _scene_text(scene, root_name, picks, bottoms, start_y, finish_y, tiles)
	for tile in tiles:
		tile.free()
	var file := FileAccess.open(scene.resource_path, FileAccess.WRITE)
	if file == null:
		return "écriture impossible (%s)." % error_string(FileAccess.get_open_error())
	file.store_string(text)
	file.close()
	return ""


func _scene_text(scene: PackedScene, root_name: String, picks: Array[PackedScene], bottoms: Array[float], start_y: float, finish_y: float, tiles: Array[RoadTile]) -> String:
	var ids := {}  # chemin -> id de ext_resource
	var ext := PackedStringArray()
	ext.append(_ext_resource("Script", TRACK_SCRIPT, "1_track", ids))
	ext.append(_ext_resource("PackedScene", START_LINE, "2_start", ids))
	ext.append(_ext_resource("PackedScene", FINISH_LINE, "3_finish", ids))
	for pick in picks:
		if not ids.has(pick.resource_path):
			var id := "%d_%s" % [ids.size() + 1, pick.resource_path.get_file().get_basename()]
			ext.append(_ext_resource("PackedScene", pick.resource_path, id, ids))

	var lines := PackedStringArray()
	lines.append('[gd_scene format=3 uid="%s"]' % _uid(scene.resource_path))
	lines.append("")
	lines.append_array(ext)
	lines.append("")
	lines.append('[node name="%s" type="Node2D" unique_id=%d]' % [root_name, _node_id()])
	lines.append('script = ExtResource("%s")' % ids[TRACK_SCRIPT])
	lines.append("")
	lines.append('[node name="Tiles" type="Node2D" parent="." unique_id=%d]' % _node_id())
	for i in picks.size():
		lines.append("")
		lines.append('[node name="Tile%02d" parent="Tiles" unique_id=%d instance=ExtResource("%s")]' % [i, _node_id(), ids[picks[i].resource_path]])
		if bottoms[i] != 0.0:
			lines.append("position = Vector2(0, %s)" % _num(bottoms[i]))
	for line: Array in [["Start", START_LINE, start_y], ["Finish", FINISH_LINE, finish_y]]:
		var span := _lanes_span(tiles, bottoms, line[2])
		lines.append("")
		lines.append('[node name="%s" parent="." unique_id=%d instance=ExtResource("%s")]' % [line[0], _node_id(), ids[line[1]]])
		lines.append("position = Vector2(%s, %s)" % [_num((span.x + span.y) / 2.0), _num(line[2])])
		lines.append("width = %s" % _num(span.y - span.x))
	lines.append("")
	return "\n".join(lines)


## Bords gauche (x) et droit (y) de l'ensemble des voies à la hauteur y, comme la ligne de
## départ de la course infinie.
func _lanes_span(tiles: Array[RoadTile], bottoms: Array[float], y: float) -> Vector2:
	var index := 0
	while index + 1 < tiles.size() and y <= bottoms[index] - tiles[index].length:
		index += 1
	var tile := tiles[index]
	var left := INF
	var right := -INF
	for lane in tile.lane_count():
		var x := tile.lane_x(lane, y - bottoms[index])
		left = minf(left, x - Road.LANE_WIDTH / 2.0)
		right = maxf(right, x + Road.LANE_WIDTH / 2.0)
	return Vector2(left, right)


func _ext_resource(type: String, path: String, id: String, ids: Dictionary) -> String:
	ids[path] = id
	return '[ext_resource type="%s" uid="%s" path="%s" id="%s"]' % [type, _uid(path), path, id]


func _uid(path: String) -> String:
	return ResourceUID.id_to_text(ResourceLoader.get_resource_uid(path))


func _node_id() -> int:
	return randi_range(1, 0x7fffffff)


func _num(value: float) -> String:
	return str(snappedf(value, 0.001)).trim_suffix(".0")
