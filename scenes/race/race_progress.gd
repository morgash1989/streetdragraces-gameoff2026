extends Control
## Progression verticale : départ en bas, arrivée en haut. Le joueur est cerclé de blanc.

const MARGIN := 12.0

var _player: Car
var _opponent: Car
var _distance := 1.0


func setup(player: Car, opponent: Car, distance: float) -> void:
	_player = player
	_opponent = opponent
	_distance = distance


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var x := size.x / 2.0
	var top := MARGIN
	var bottom := size.y - MARGIN
	draw_line(Vector2(x, top), Vector2(x, bottom), Color(1, 1, 1, 0.4), 4.0)
	draw_rect(Rect2(x - 12.0, top - 6.0, 24.0, 6.0), Color.WHITE)  # ligne d'arrivée
	if _opponent:
		_draw_marker(_opponent, x, top, bottom, Color.BLACK)
	if _player:
		_draw_marker(_player, x, top, bottom, Color.WHITE)


func _draw_marker(car: Car, x: float, top: float, bottom: float, outline: Color) -> void:
	var progress := clampf(car.distance / _distance, 0.0, 1.0)
	var pos := Vector2(x, lerpf(bottom, top, progress))
	draw_circle(pos, 11.0, outline)
	draw_circle(pos, 8.0, car.data.color)
