@tool
class_name ParkingSpot
extends Node2D
## Place de parking (parking_spot.tscn), à poser dans une tuile. En course infinie, s'arrêter
## avec le centre de la voiture dans le rectangle termine la course et encaisse les gains.
## Les voitures ne quittent pas les voies : la place doit être posée sur une voie, par
## exemple une voie qui s'écarte sur le bas-côté.

const GROUP := &"parking_spots"

## Taille du rectangle (px), centré sur le nœud.
@export var size := Vector2(150.0, 320.0):
	set(value):
		size = value
		queue_redraw()
		update_configuration_warnings()
## Dessine le marquage au sol. À couper si le décor de la tuile le dessine déjà.
@export var show_marking := true:
	set(value):
		show_marking = value
		queue_redraw()
@export var marking_color := Color(1.0, 1.0, 1.0, 0.85):
	set(value):
		marking_color = value
		queue_redraw()


func _ready() -> void:
	if Engine.is_editor_hint():
		set_notify_transform(true)
	else:
		add_to_group(GROUP)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED:
		update_configuration_warnings()


## Vrai si `point` (coordonnées globales) est dans la place.
func contains(point: Vector2) -> bool:
	var local := to_local(point)
	return absf(local.x) <= size.x / 2.0 and absf(local.y) <= size.y / 2.0


func _get_configuration_warnings() -> PackedStringArray:
	var tile := _get_tile()
	if tile == null:
		return ["La place doit être dans une tuile de route (RoadTile)."]
	var center := tile.to_local(global_position)
	for i in tile.lane_count():
		if contains(tile.to_global(Vector2(tile.lane_x(i, center.y), center.y))):
			return []
	return ["Aucune voie ne passe dans la place : la voiture ne pourra jamais s'y arrêter."]


func _draw() -> void:
	if not show_marking:
		return
	draw_rect(Rect2(-size / 2.0, size), marking_color, false, 6.0)
	var font := ThemeDB.fallback_font
	var font_size := int(minf(size.x, size.y) * 0.6)
	var text_size := font.get_string_size("P", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var baseline := (font.get_ascent(font_size) - font.get_descent(font_size)) / 2.0
	draw_string(font, Vector2(-text_size.x / 2.0, baseline), "P", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, marking_color)


func _get_tile() -> RoadTile:
	var node := get_parent()
	while node and not node is RoadTile:
		node = node.get_parent()
	return node as RoadTile
