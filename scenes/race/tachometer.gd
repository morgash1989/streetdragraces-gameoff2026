extends Control
## Compte-tours placeholder dessiné en code.
## Zone bleue : régime de départ idéal. Zone verte : passage de rapport parfait.

const START_ANGLE := PI * 0.75
const END_ANGLE := PI * 2.25
const ARC_WIDTH := 10.0
const REDLINE_WIDTH := 400.0  # tr/min
const COLOR_DIAL := Color(0.3, 0.3, 0.33)
const COLOR_LAUNCH := Color(0.3, 0.6, 1.0)
const COLOR_PERFECT := Color(0.3, 1.0, 0.4)
const COLOR_REDLINE := Color(1.0, 0.25, 0.2)
const COLOR_NEEDLE := Color(1.0, 0.6, 0.2)

var car: Car


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if car == null or car.data == null:
		return
	var data := car.data
	var center := size / 2.0
	var radius := minf(size.x, size.y) / 2.0 - ARC_WIDTH
	var font := get_theme_default_font()

	draw_circle(center, radius + ARC_WIDTH, Color(0, 0, 0, 0.6))
	draw_arc(center, radius, START_ANGLE, END_ANGLE, 64, COLOR_DIAL, ARC_WIDTH)
	if car.launched:
		_draw_zone(center, radius, data.perfect_shift_min_rpm, data.perfect_shift_max_rpm, COLOR_PERFECT)
	else:
		_draw_zone(center, radius, data.launch_min_rpm, data.launch_max_rpm, COLOR_LAUNCH)
	_draw_zone(center, radius, data.max_rpm - REDLINE_WIDTH, data.max_rpm, COLOR_REDLINE)

	# Graduations tous les 1000 tr/min.
	for k in floori(data.max_rpm / 1000.0) + 1:
		var dir := Vector2.from_angle(_rpm_to_angle(k * 1000.0))
		draw_line(center + dir * (radius - 16.0), center + dir * (radius - 4.0), Color.WHITE, 2.0)
		draw_string(font, center + dir * (radius - 32.0) + Vector2(-5.0, 6.0), str(k), HORIZONTAL_ALIGNMENT_LEFT, -1, 16)

	var in_zone := car.launched and car.rpm >= data.perfect_shift_min_rpm and car.rpm <= data.perfect_shift_max_rpm
	var needle_color := COLOR_PERFECT if in_zone else COLOR_NEEDLE
	var needle_dir := Vector2.from_angle(_rpm_to_angle(car.rpm))
	draw_line(center, center + needle_dir * (radius - 8.0), needle_color, 4.0, true)
	draw_circle(center, 7.0, needle_color)
	# Rapport engagé, dans l'ouverture en bas du cadran.
	draw_string(font, center + Vector2(-40.0, radius * 0.8), str(car.gear + 1), HORIZONTAL_ALIGNMENT_CENTER, 80.0, 56, needle_color)


func _draw_zone(center: Vector2, radius: float, from_rpm: float, to_rpm: float, color: Color) -> void:
	draw_arc(center, radius, _rpm_to_angle(from_rpm), _rpm_to_angle(to_rpm), 16, color, ARC_WIDTH)


func _rpm_to_angle(rpm: float) -> float:
	return lerpf(START_ANGLE, END_ANGLE, clampf(rpm / car.data.max_rpm, 0.0, 1.0))
