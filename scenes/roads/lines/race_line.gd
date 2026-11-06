@tool
class_name RaceLine
extends Node2D
## Ligne de départ ou d'arrivée : damier noir et blanc centré sur la position du nœud.
## Dans une piste (RoadTrack), la position en y de ces lignes fixe la distance de la course.
## Le décor de la ligne (arche, marquage au sol…) s'ajoute en enfant dans sa scène.

enum Kind { START, FINISH }

const CHECKER_SIZE := 14.0

@export var kind := Kind.START
## Largeur du damier (px), centrée sur le nœud.
@export var width := 256.0:
	set(value):
		width = value
		queue_redraw()


func _ready() -> void:
	set_process(Engine.is_editor_hint())


func _process(_delta: float) -> void:
	queue_redraw()  # éditeur : la distance affichée suit les déplacements de la ligne


func _draw() -> void:
	var left := -width / 2.0
	var columns := ceili(width / CHECKER_SIZE)
	for row in 2:
		for col in columns:
			var x := left + col * CHECKER_SIZE
			var color := Color.WHITE if (row + col) % 2 == 0 else Color.BLACK
			draw_rect(Rect2(x, -CHECKER_SIZE + row * CHECKER_SIZE, minf(CHECKER_SIZE, width / 2.0 - x), CHECKER_SIZE), color)
	if Engine.is_editor_hint() and kind == Kind.FINISH and get_parent() is RoadTrack:
		var text := "%.1f m" % get_parent().get_distance_m()
		draw_string(ThemeDB.fallback_font, Vector2(width / 2.0 + 16.0, 12.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 36, Color.YELLOW)
