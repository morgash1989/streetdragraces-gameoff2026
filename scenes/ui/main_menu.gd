extends Control


func _ready() -> void:
	%PlayButton.pressed.connect(SceneManager.change_scene.bind(SceneManager.LEVEL_SELECT))
	%OptionsButton.pressed.connect(SceneManager.change_scene.bind(SceneManager.OPTIONS))
	%CreditsButton.pressed.connect(SceneManager.change_scene.bind(SceneManager.CREDITS))
	%QuitButton.pressed.connect(get_tree().quit)
	%QuitButton.visible = not OS.has_feature("web")
	%PlayButton.grab_focus()
