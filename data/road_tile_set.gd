class_name RoadTileSet
extends Resource
## Catalogue des tuiles de route. Une tuile peut suivre une autre si son `entry` porte
## le même nom que le `exit` de la précédente.

@export var tiles: Array[PackedScene] = []

## Connecteurs lus une fois dans chaque scène : { scene, entry, exit, weight }.
var _infos: Array[Dictionary] = []


## Tire une tuile qui peut entrer par `connector`, selon les poids. null s'il n'y en a aucune.
func pick(connector: StringName, rng: RandomNumberGenerator) -> PackedScene:
	var scenes: Array[PackedScene] = []
	var weights := PackedFloat32Array()
	for info in _get_infos():
		if info.entry == connector and info.weight > 0.0:
			scenes.append(info.scene)
			weights.append(info.weight)
	if scenes.is_empty():
		return null
	return scenes[rng.rand_weighted(weights)]


## Problèmes du catalogue : tuiles invalides, voies mal raccordées entre tuiles d'un même
## connecteur, connecteurs de sortie qu'aucune tuile ne prend en entrée.
func check() -> PackedStringArray:
	var problems := PackedStringArray()
	var profiles := {}  # connecteur -> [profil des voies, tuile de référence]
	var entries := {}
	for scene in tiles:
		var tile := scene.instantiate() as RoadTile
		var file := scene.resource_path.get_file()
		if tile == null:
			problems.append("%s : la racine n'est pas une RoadTile." % file)
			continue
		for problem in tile.get_problems():
			problems.append("%s : %s" % [file, problem])
		entries[tile.entry] = true
		for side in [[tile.entry, 0.0, "entrée"], [tile.exit, -tile.length, "sortie"]]:
			var profile := tile.lane_profile(side[1])
			var label := "%s (%s)" % [file, side[2]]
			if not profiles.has(side[0]):
				profiles[side[0]] = [profile, label]
			elif not _same_profile(profile, profiles[side[0]][0]):
				problems.append("« %s » : voies en %s dans %s, mais en %s dans %s." % [side[0], profile, label, profiles[side[0]][0], profiles[side[0]][1]])
		tile.free()
	for connector in profiles:
		if not entries.has(connector):
			problems.append("Aucune tuile n'entre par « %s » : la route s'arrêterait là." % connector)
	return problems


func _get_infos() -> Array[Dictionary]:
	if _infos.is_empty():
		for scene in tiles:
			var tile := scene.instantiate() as RoadTile
			if tile == null:
				push_error("RoadTileSet : %s n'est pas une RoadTile." % scene.resource_path)
				continue
			_infos.append({scene = scene, entry = tile.entry, exit = tile.exit, weight = tile.weight})
			tile.free()
	return _infos


func _same_profile(a: PackedFloat32Array, b: PackedFloat32Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if absf(a[i] - b[i]) > RoadTile.TOLERANCE:
			return false
	return true
