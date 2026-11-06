extends Control


func _ready() -> void:
	%BackButton.pressed.connect(SceneManager.change_scene.bind(SceneManager.MAIN_MENU))
	%BackButton.grab_focus()
