extends SceneTree
## Regenerates the camera edge fades (textures/fade_left.png, fade_right.png).
## Smooth black alpha gradient, no dithering (dithering shimmers when zooming).
## Run: Godot --headless --path . --script res://tools/generate_fades.gd

const WIDTH := 800
const HEIGHT := 1800

## Transparency stops for fade_left, columns counted from the outer (left) edge:
## [column, transparency]. Linear in between, clamped outside.
const STOPS := [
	[200.0, 0.0],
	[400.0, 0.25],
	[600.0, 1.0],
]


func _initialize() -> void:
	var left := Image.create_empty(WIDTH, HEIGHT, false, Image.FORMAT_RGBA8)
	var right := Image.create_empty(WIDTH, HEIGHT, false, Image.FORMAT_RGBA8)
	for x in WIDTH:
		var a := 1.0 - _transparency(float(x))
		var c := Color(0, 0, 0, a)
		left.fill_rect(Rect2i(x, 0, 1, HEIGHT), c)
		right.fill_rect(Rect2i(WIDTH - 1 - x, 0, 1, HEIGHT), c)
	left.save_png("res://textures/fade_left.png")
	right.save_png("res://textures/fade_right.png")
	print("fades written")
	quit()


func _transparency(x: float) -> float:
	if x <= STOPS[0][0]:
		return STOPS[0][1]
	for i in range(1, STOPS.size()):
		var x0: float = STOPS[i - 1][0]
		var x1: float = STOPS[i][0]
		if x <= x1:
			return lerpf(STOPS[i - 1][1], STOPS[i][1], (x - x0) / (x1 - x0))
	return STOPS[-1][1]
