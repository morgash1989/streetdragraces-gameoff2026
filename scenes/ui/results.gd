extends Control
## Écran de résultats : lit GameState.last_result, rempli par la course.

const COLOR_WIN := Color(0.3, 1.0, 0.4)
const COLOR_LOSE := Color(1.0, 0.35, 0.3)

## Course sélectionnée en ouvrant le choix des courses : la suivante après une victoire.
## Calculée une seule fois : un double appui ne doit pas sauter de course.
var _menu_level_index := GameState.current_level_index


func _ready() -> void:
	if GameState.endless_mode:
		_show_endless(GameState.last_result)
	else:
		_show_level(GameState.last_result)
	%Money.text = "Argent : %s" % GameState.format_money(GameState.money)
	%RetryButton.pressed.connect(SceneManager.change_scene.bind(SceneManager.RACE))
	%MenuButton.pressed.connect(_on_menu_pressed)
	%GarageButton.pressed.connect(SceneManager.open_garage)
	# Après une victoire, la suite logique est la course suivante, via le choix des courses.
	if _menu_level_index != GameState.current_level_index:
		%MenuButton.grab_focus()
	elif not %RetryButton.disabled:
		%RetryButton.grab_focus()
	else:
		%MenuButton.grab_focus()


func _show_level(result: Dictionary) -> void:
	var level := GameState.current_level()
	var won: bool = result.get("won", false)
	var crashed: bool = result.get("crashed", false)
	var traffic: bool = result.get("traffic", false)
	var bet: int = result.get("bet", 0)
	# Argent gagné ou perdu par rapport à avant la mise.
	var gain: int = result.get("gain", bet if won else -bet)

	%Title.text = "VICTOIRE !" if won else ("ACCIDENT !" if crashed else "DÉFAITE")
	%Title.modulate = COLOR_WIN if won else COLOR_LOSE
	%LevelName.text = level.title + ("  —  avec circulation" if traffic else "")
	%PlayerTime.text = "Ton temps : %s" % _time_text(result.get("player_time", -1.0))
	if level.opponent:
		%OpponentTime.text = "%s : %s" % [level.opponent.display_name, _time_text(result.get("opponent_time", -1.0))]
	else:
		%OpponentTime.text = "Temps à battre : %s" % GameState.format_time(level.target_time)
	%BestTime.text = "Record : %s" % _time_text(result.get("best_time", -1.0))
	if result.get("new_record", false):
		%BestTime.text += "  —  NOUVEAU RECORD !"
	%Gain.visible = bet > 0
	if won:
		%Gain.text = "Mise gagnée : +%s" % GameState.format_money(gain)
		if traffic:
			%Gain.text += "  (mise triplée)"
	elif gain >= 0:
		%Gain.text = "Course finie : mise rendue + %s" % GameState.format_money(gain)
	else:
		%Gain.text = "Mise perdue : -%s" % GameState.format_money(-gain)
	%Gain.modulate = COLOR_WIN if gain >= 0 else COLOR_LOSE

	if won and GameState.has_next_level():
		_menu_level_index = GameState.current_level_index + 1
	if not level.has_bet():
		GameState.bet = 0
	elif GameState.can_afford(level):
		GameState.bet = clampi(GameState.bet, level.min_bet, GameState.max_bet(level))
		if GameState.bet > 0:
			%RetryButton.text = "Rejouer (%s)" % GameState.format_money(GameState.bet)
	else:
		%RetryButton.disabled = true
		%RetryButton.text = "Pas assez d'argent"
	# Rejouer garde le mode choisi : avec circulation s'il est ouvert.
	GameState.traffic_mode = traffic and GameState.has_traffic_mode(GameState.current_level_index)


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


func _on_menu_pressed() -> void:
	GameState.current_level_index = _menu_level_index
	SceneManager.change_scene(SceneManager.LEVEL_SELECT)


func _time_text(seconds: float) -> String:
	return GameState.format_time(seconds) if seconds >= 0.0 else "—"
