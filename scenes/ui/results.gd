extends Control
## Écran de résultats : lit GameState.last_result, rempli par la course.

const COLOR_WIN := Color(0.3, 1.0, 0.4)
const COLOR_LOSE := Color(1.0, 0.35, 0.3)

# Calculé une seule fois : un double appui sur « Course suivante » ne doit pas sauter de course.
var _next_level_index := GameState.current_level_index + 1


func _ready() -> void:
	if GameState.endless_mode:
		_show_endless(GameState.last_result)
	else:
		_show_level(GameState.last_result)
	%Money.text = "Argent : %s" % GameState.format_money(GameState.money)
	%NextButton.pressed.connect(_on_next_pressed)
	%RetryButton.pressed.connect(SceneManager.change_scene.bind(SceneManager.RACE))
	%MenuButton.pressed.connect(SceneManager.change_scene.bind(SceneManager.LEVEL_SELECT))
	%GarageButton.pressed.connect(SceneManager.open_garage)
	if %NextButton.visible:
		%NextButton.grab_focus()
	elif not %RetryButton.disabled:
		%RetryButton.grab_focus()
	else:
		%MenuButton.grab_focus()


func _show_level(result: Dictionary) -> void:
	var level := GameState.current_level()
	var won: bool = result.get("won", false)
	var bet: int = result.get("bet", 0)

	%Title.text = "VICTOIRE !" if won else "DÉFAITE"
	%Title.modulate = COLOR_WIN if won else COLOR_LOSE
	%LevelName.text = level.title
	%PlayerTime.text = "Ton temps : %s" % _time_text(result.get("player_time", -1.0))
	if level.opponent:
		%OpponentTime.text = "%s : %s" % [level.opponent.display_name, _time_text(result.get("opponent_time", -1.0))]
	else:
		%OpponentTime.text = "Temps à battre : %s" % GameState.format_time(level.target_time)
	%BestTime.text = "Record : %s" % _time_text(result.get("best_time", -1.0))
	if result.get("new_record", false):
		%BestTime.text += "  —  NOUVEAU RECORD !"
	%Gain.visible = bet > 0
	%Gain.text = "Mise gagnée : +%s" % GameState.format_money(bet) if won else "Mise perdue : -%s" % GameState.format_money(bet)
	%Gain.modulate = COLOR_WIN if won else COLOR_LOSE

	# La course suivante passe par le choix des courses, pour choisir la mise.
	%NextButton.visible = won and GameState.has_next_level()
	if not level.has_bet():
		GameState.bet = 0
	elif GameState.can_afford(level):
		GameState.bet = clampi(GameState.bet, level.min_bet, GameState.max_bet(level))
		if GameState.bet > 0:
			%RetryButton.text = "Rejouer (%s)" % GameState.format_money(GameState.bet)
	else:
		%RetryButton.disabled = true
		%RetryButton.text = "Pas assez d'argent"


func _show_endless(result: Dictionary) -> void:
	var crashed: bool = result.get("crashed", false)
	%Title.text = "ACCIDENT !" if crashed else "GARÉ !"
	%Title.modulate = COLOR_LOSE if crashed else COLOR_WIN
	%LevelName.text = "Course infinie"
	%PlayerTime.text = "Distance : %s m" % GameState.format_number(floori(result.get("distance", 0.0)))
	%OpponentTime.text = "Score : %s pts" % GameState.format_number(result.get("points", 0))
	%BestTime.text = "Record : %s pts" % GameState.format_number(result.get("best_score", 0))
	if result.get("new_record", false):
		%BestTime.text += "  —  NOUVEAU RECORD !"
	%Gain.text = "Gain : +%s" % GameState.format_money(result.get("earnings", 0))
	if crashed:
		%Gain.text += "  (accident : -%s)" % GameState.format_money(result.get("crash_loss", 0))
	%Gain.modulate = COLOR_WIN
	%NextButton.visible = false


func _on_next_pressed() -> void:
	GameState.current_level_index = _next_level_index
	SceneManager.change_scene(SceneManager.LEVEL_SELECT)


func _time_text(seconds: float) -> String:
	return GameState.format_time(seconds) if seconds >= 0.0 else "—"
