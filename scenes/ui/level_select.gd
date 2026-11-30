extends Control
## Liste des courses. Une course est verrouillée tant que la précédente n'est pas gagnée, et
## demande au moins sa mise min. Choisir une course ouvre le choix de la mise ; une course sans
## adversaire (le tuto) n'en a pas et se lance directement.
## La course infinie, toujours ouverte, est en fin de liste : c'est là qu'on gagne de l'argent.
## Les boutons ne montrent que le nom et la distance (et un cadenas si la course est
## verrouillée) ; record, mise et raison d'un bouton désactivé sont dans la description.

const BUTTON_SIZE := Vector2(620.0, 52.0)
const LOCK_ICON := preload("res://textures/ui/lock.svg")
const ENDLESS_DESCRIPTION := "Une route sans fin et de la circulation. Chaque mètre rapporte, d'autant plus que tu roules vite. Gare-toi sur une place de parking pour encaisser : un accident te coûte une partie des gains."

var _bet_level: LevelData


func _ready() -> void:
	%BackButton.pressed.connect(SceneManager.change_scene.bind(SceneManager.MAIN_MENU))
	%GarageButton.pressed.connect(SceneManager.open_garage)
	%BetSlider.value_changed.connect(_on_bet_changed)
	%BetButton.pressed.connect(_on_bet_confirmed)
	%CancelButton.pressed.connect(_close_bet)
	%Money.text = "Argent : %s" % GameState.format_money(GameState.money)
	for i in GameState.levels.size():
		%LevelList.add_child(_make_level_button(i))
	%LevelList.add_child(_make_endless_button())
	var focus_index := GameState.levels.size() if GameState.endless_mode else mini(GameState.current_level_index, GameState.levels.size() - 1)
	var focus: Button = %LevelList.get_child(focus_index)
	(focus if not focus.disabled else %LevelList.get_child(-1)).grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if %BetPanel.visible and event.is_action_pressed("ui_cancel"):
		_close_bet()
		get_viewport().set_input_as_handled()


func _make_level_button(index: int) -> Button:
	var level := GameState.levels[index]
	var button := _make_button("%d. %s  —  %d m" % [index + 1, level.title, roundi(level.get_distance_m())])
	button.disabled = _blocked_reason(index) != ""
	if level.track != null and not GameState.is_unlocked(index):
		button.icon = LOCK_ICON
	button.pressed.connect(_on_level_pressed.bind(index))
	button.focus_entered.connect(_show_description.bind(index))
	button.mouse_entered.connect(_show_description.bind(index))
	return button


func _make_endless_button() -> Button:
	var button := _make_button("∞  Course infinie")
	button.pressed.connect(_start_endless)
	button.focus_entered.connect(_show_endless_description)
	button.mouse_entered.connect(_show_endless_description)
	return button


## Bouton de largeur fixe : un texte trop long finit par « … » au lieu d'élargir la liste.
func _make_button(text: String) -> Button:
	var button := Button.new()
	button.custom_minimum_size = BUTTON_SIZE
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	button.clip_text = true
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.text = text
	return button


## Pourquoi la course ne peut pas être lancée, "" si elle peut l'être.
func _blocked_reason(index: int) -> String:
	var level := GameState.levels[index]
	if level.track == null:
		return "Pas encore de piste pour cette course."
	if not GameState.is_unlocked(index):
		return "Verrouillée : gagne la course précédente pour l'ouvrir."
	if not GameState.can_afford(level):
		return "Il te faut au moins %s pour miser (tu as %s)." % [GameState.format_money(level.min_bet), GameState.format_money(GameState.money)]
	return ""


func _show_description(index: int) -> void:
	var level := GameState.levels[index]
	var lines := PackedStringArray([level.description, ""])
	if level.opponent:
		lines.append("Adversaire : %s" % level.opponent.display_name)
	else:
		lines.append("Contre-la-montre : %s à battre" % GameState.format_time(level.target_time))
	if level.has_bet():
		lines.append("Mise : de %s à %s" % [GameState.format_money(level.min_bet), GameState.format_money(level.max_bet)])
	else:
		lines.append("Sans mise")
	if GameState.best_times.has(index):
		lines.append("Record : %s" % GameState.format_time(GameState.best_times[index]))
	var reason := _blocked_reason(index)
	if reason != "":
		lines.append("")
		lines.append(reason)
	%Description.text = "\n".join(lines)


func _show_endless_description() -> void:
	var text := ENDLESS_DESCRIPTION
	if GameState.best_endless_score > 0:
		text += "\n\nRecord : %s pts" % GameState.format_number(GameState.best_endless_score)
	%Description.text = text


func _on_level_pressed(index: int) -> void:
	if GameState.levels[index].has_bet():
		_open_bet(index)
	else:
		GameState.current_level_index = index
		GameState.bet = 0
		_start_level()


func _open_bet(index: int) -> void:
	GameState.current_level_index = index
	_bet_level = GameState.levels[index]
	%LevelList.hide()
	%BackButton.hide()
	%GarageButton.hide()
	%BetPanel.show()
	%BetSlider.min_value = _bet_level.min_bet
	%BetSlider.max_value = GameState.max_bet(_bet_level)
	%BetSlider.value = clampi(GameState.bet, _bet_level.min_bet, GameState.max_bet(_bet_level))
	_on_bet_changed(%BetSlider.value)
	%BetSlider.grab_focus()


func _close_bet() -> void:
	%BetPanel.hide()
	%LevelList.show()
	%BackButton.show()
	%GarageButton.show()
	%LevelList.get_child(GameState.current_level_index).grab_focus()


func _on_bet_changed(value: float) -> void:
	var amount := roundi(value)
	%BetLabel.text = "Mise : %s" % GameState.format_money(amount)
	%Description.text = "%s — de %s à %s (tu as %s).\nVictoire : mise rendue doublée. Défaite, abandon ou nouveau départ : mise perdue." % [
		_bet_level.title,
		GameState.format_money(_bet_level.min_bet),
		GameState.format_money(_bet_level.max_bet),
		GameState.format_money(GameState.money),
	]


func _on_bet_confirmed() -> void:
	GameState.bet = roundi(%BetSlider.value)
	_start_level()


func _start_level() -> void:
	GameState.endless_mode = false
	SceneManager.change_scene(SceneManager.RACE)


func _start_endless() -> void:
	GameState.endless_mode = true
	SceneManager.change_scene(SceneManager.RACE)
