extends CanvasLayer
## Changements de scène avec fondu au noir. Autoload : SceneManager.

const MAIN_MENU := "res://scenes/ui/main_menu.tscn"
const LEVEL_SELECT := "res://scenes/ui/level_select.tscn"
const RACE := "res://scenes/race/race.tscn"
const RESULTS := "res://scenes/ui/results.tscn"
const OPTIONS := "res://scenes/ui/options.tscn"
const CREDITS := "res://scenes/ui/credits.tscn"

const FADE_TIME := 0.25

var _fade := ColorRect.new()
var _busy := false


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_fade.color = Color.BLACK
	_fade.modulate.a = 0.0
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_fade)


func change_scene(path: String) -> void:
	if _busy:
		return
	_busy = true
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	await _fade_to(1.0)
	get_tree().paused = false
	get_tree().change_scene_to_file(path)
	await _fade_to(0.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_busy = false


func reload_scene() -> void:
	change_scene(get_tree().current_scene.scene_file_path)


func _fade_to(alpha: float) -> void:
	var tween := create_tween()
	tween.tween_property(_fade, "modulate:a", alpha, FADE_TIME)
	await tween.finished
