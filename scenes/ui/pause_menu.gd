extends Control
## Menu pause superposé à la course. process_mode = Always pour recevoir l'entrée en pause.


func _ready() -> void:
	hide()
	%ResumeButton.pressed.connect(_set_paused.bind(false))
	%RestartButton.pressed.connect(SceneManager.reload_scene)
	%QuitButton.pressed.connect(SceneManager.change_scene.bind(SceneManager.LEVEL_SELECT))
	# Quitter ou recommencer en course fait perdre la mise prise au départ, ou les gains en cours.
	var loss := tr("gains perdus") if GameState.endless_mode else tr("mise perdue") if GameState.bet > 0 else ""
	if loss:
		%RestartButton.text = "%s (%s)" % [tr("Recommencer"), loss]
		%QuitButton.text = "%s (%s)" % [tr("Quitter la course"), loss]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		_set_paused(not get_tree().paused)
		get_viewport().set_input_as_handled()


func _set_paused(paused: bool) -> void:
	get_tree().paused = paused
	visible = paused
	if paused:
		%ResumeButton.grab_focus()
