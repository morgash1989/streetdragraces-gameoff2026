extends Control


func _ready() -> void:
	%VolumeSlider.value = GameState.master_volume
	%FullscreenCheck.button_pressed = GameState.fullscreen
	%VolumeSlider.value_changed.connect(_on_volume_changed)
	%FullscreenCheck.toggled.connect(_on_fullscreen_toggled)
	%AssistCheck.button_pressed = GameState.steering_assist
	%AssistCheck.toggled.connect(_on_assist_toggled)
	%BackButton.pressed.connect(_on_back_pressed)
	%VolumeSlider.grab_focus()


func _on_volume_changed(value: float) -> void:
	GameState.master_volume = value
	GameState.apply_settings()


func _on_fullscreen_toggled(enabled: bool) -> void:
	GameState.fullscreen = enabled
	GameState.apply_settings()


func _on_assist_toggled(enabled: bool) -> void:
	GameState.steering_assist = enabled


func _on_back_pressed() -> void:
	GameState.save_game()
	SceneManager.change_scene(SceneManager.MAIN_MENU)
