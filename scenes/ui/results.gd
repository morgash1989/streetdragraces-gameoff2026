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
	%Money.text = tr("Argent : %s") % GameState.format_money(GameState.money)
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

	%Title.text = tr("VICTOIRE !") if won else (tr("ACCIDENT !") if crashed else tr("DÉFAITE"))
	%Title.modulate = COLOR_WIN if won else COLOR_LOSE
	%LevelName.text = tr(level.title) + ("  —  " + tr("avec circulation") if traffic else "")
	%PlayerTime.text = tr("Ton temps : %s") % _time_text(result.get("player_time", -1.0))
	if level.opponent:
		%OpponentTime.text = tr("%s : %s") % [tr(level.opponent.display_name), _time_text(result.get("opponent_time", -1.0))]
	else:
		%OpponentTime.text = tr("Temps à battre : %s") % GameState.format_time(level.target_time)
	%BestTime.text = tr("Record : %s") % _time_text(result.get("best_time", -1.0))
	if result.get("new_record", false):
		%BestTime.text += "  —  " + tr("NOUVEAU RECORD !")
	%Gain.visible = bet > 0
	if won:
		%Gain.text = tr("Mise gagnée : +%s") % GameState.format_money(gain)
		if traffic:
			%Gain.text += "  (%s)" % tr("mise triplée")
	elif traffic and not crashed and gain > -bet:
		# Mode circulation, arrivée sans victoire : une partie de la mise est rendue.
		%Gain.text = tr("Course finie : moitié de la mise rendue (-%s)") % GameState.format_money(-gain)
	else:
		%Gain.text = tr("Mise perdue : -%s") % GameState.format_money(-gain)
	%Gain.modulate = COLOR_WIN if gain >= 0 else COLOR_LOSE

	if won and GameState.has_next_level():
		_menu_level_index = GameState.current_level_index + 1
	if not level.has_bet():
		GameState.bet = 0
	elif GameState.can_afford(level):
		GameState.bet = clampi(GameState.bet, level.min_bet, GameState.max_bet(level))
		if GameState.bet > 0:
			%RetryButton.text = tr("Rejouer (%s)") % GameState.format_money(GameState.bet)
	else:
		%RetryButton.disabled = true
		%RetryButton.text = tr("Pas assez d'argent")
	# Rejouer garde le mode choisi : avec circulation s'il est ouvert.
	GameState.traffic_mode = traffic and GameState.has_traffic_mode(GameState.current_level_index)


func _show_endless(result: Dictionary) -> void:
	var crashed: bool = result.get("crashed", false)
	%Title.text = tr("ACCIDENT !") if crashed else tr("GARÉ !")
	%Title.modulate = COLOR_LOSE if crashed else COLOR_WIN
	%LevelName.text = tr("Course infinie")
	%PlayerTime.text = tr("Distance : %s m") % GameState.format_number(floori(result.get("distance", 0.0)))
	%OpponentTime.text = tr("Score : %s pts") % GameState.format_number(result.get("points", 0))
	%BestTime.text = tr("Record : %s pts") % GameState.format_number(result.get("best_score", 0))
	if result.get("new_record", false):
		%BestTime.text += "  —  " + tr("NOUVEAU RECORD !")
	# Accident : le total, la perte (plafonnée), puis le gain final.
	var earnings: int = result.get("earnings", 0)
	var loss: int = result.get("crash_loss", 0)
	%Breakdown.visible = crashed
	if crashed:
		%Breakdown.text = "%s\n%s" % [
			tr("Total : %s") % GameState.format_money(earnings + loss),
			tr("Réparations : -%s") % GameState.format_money(loss),
		]
	%Gain.text = tr("Gain : +%s") % GameState.format_money(earnings)
	%Gain.modulate = COLOR_WIN


func _on_menu_pressed() -> void:
	GameState.current_level_index = _menu_level_index
	SceneManager.change_scene(SceneManager.LEVEL_SELECT)


func _time_text(seconds: float) -> String:
	return GameState.format_time(seconds) if seconds >= 0.0 else "—"
