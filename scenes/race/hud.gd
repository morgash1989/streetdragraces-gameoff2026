class_name RaceHUD
extends Control
## HUD de course : chrono, compte-tours, vitesse, progression et messages.

const FEEDBACK := {
	Car.Feedback.PERFECT_SHIFT: ["PARFAIT !", Color(0.3, 1.0, 0.4)],
	Car.Feedback.GOOD_SHIFT: ["BIEN", Color(0.8, 1.0, 0.4)],
	Car.Feedback.EARLY_SHIFT: ["TROP TÔT", Color(1.0, 0.7, 0.2)],
	Car.Feedback.LATE_SHIFT: ["TROP TARD", Color(1.0, 0.45, 0.2)],
	Car.Feedback.PERFECT_LAUNCH: ["DÉPART PARFAIT !", Color(0.3, 1.0, 0.4)],
	Car.Feedback.WHEELSPIN: ["PATINAGE !", Color(1.0, 0.3, 0.2)],
	Car.Feedback.BOG: ["DÉPART MOU", Color(1.0, 0.7, 0.2)],
}

const MESSAGE_HOLD := 0.5
const MESSAGE_FADE := 0.4

var _player: Car
var _message_tween: Tween


## distance = INF en course infinie : la barre de progression laisse place à la distance
## parcourue et au score.
func setup(player: Car, opponent: Car, distance: float) -> void:
	_player = player
	%Tachometer.car = player
	%Progress.setup(player, opponent, distance)
	%Progress.visible = not is_inf(distance)
	%Distance.visible = is_inf(distance)
	%Score.visible = is_inf(distance)
	player.feedback.connect(_on_player_feedback)
	set_time(0.0)
	set_score(0.0, 0.0)


func set_time(seconds: float) -> void:
	%Chrono.text = GameState.format_time(seconds)


func set_score(points: float, multiplier: float) -> void:
	%Score.text = "%s pts  ×%.1f" % [GameState.format_number(floori(points)), multiplier]


## hold = INF : le message reste affiché.
func show_message(text: String, color: Color, hold := MESSAGE_HOLD) -> void:
	%Message.text = text
	%Message.modulate = color
	if _message_tween:
		_message_tween.kill()
	if is_inf(hold):
		return
	_message_tween = create_tween()
	_message_tween.tween_interval(hold)
	_message_tween.tween_property(%Message, "modulate:a", 0.0, MESSAGE_FADE)


func _process(_delta: float) -> void:
	if _player:
		%Speed.text = "%d km/h" % roundi(_player.speed * 3.6)
		if %Distance.visible:
			%Distance.text = "%d m" % floori(_player.distance)


func _on_player_feedback(kind: Car.Feedback) -> void:
	var entry: Array = FEEDBACK[kind]
	show_message(tr(entry[0]), entry[1])
