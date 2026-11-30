class_name Countdown
extends Control
## Compte à rebours de départ. Émet go au « GO ! ».

signal go

const READY_TIME := 1.5
const STEP_TIME := 0.8
const COLOR_GO := Color(0.3, 1.0, 0.4)

@onready var _label: Label = $Label
@onready var _hint: Label = $Hint


func start() -> void:
	show()
	_label.text = tr("PRÊT ?")
	await _wait(READY_TIME)
	for number in ["3", "2", "1"]:
		_label.text = number
		await _wait(STEP_TIME)
	_label.text = tr("GO !")
	_label.modulate = COLOR_GO
	_hint.hide()
	go.emit()
	await _wait(STEP_TIME)
	hide()


## Timer qui respecte la pause.
func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout
