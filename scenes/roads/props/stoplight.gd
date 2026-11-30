@tool
extends Node2D

@export
var light_color:Color

@export
var lights:Array[NodePath]:
	set(value):
		lights = value
		update_configuration_warnings()

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	for path:NodePath in lights:
		var L := get_node_or_null(path) as PointLight2D
		if L:
			L.color = light_color

func _get_configuration_warnings() -> PackedStringArray:
	var problems := PackedStringArray()
	if lights.is_empty():
		problems.append("Aucune lumière : ajouter des NodePath vers des PointLight2D dans « lights ».")
	for i in lights.size():
		var path := lights[i]
		# test si les nodepath pointent bien sur des PointLight2D
		if path.is_empty():
			problems.append("lights[%d] est vide." % i)
			continue
		var node := get_node_or_null(path)
		if node == null:
			problems.append("lights[%d] : aucun nœud trouvé à « %s »." % [i, path])
		elif not node is PointLight2D:
			problems.append("lights[%d] : « %s » est un %s, pas un PointLight2D." % [i, path, node.get_class()])
	return problems
