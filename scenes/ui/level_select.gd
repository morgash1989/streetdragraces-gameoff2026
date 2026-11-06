extends Control
## Liste des courses. Une course est verrouillée tant que la précédente n'est pas gagnée, et
## demande au moins sa mise min. Choisir une course ouvre le choix de la mise.
## La course infinie, toujours ouverte, est en fin de liste : c'est là qu'on gagne de l'argent.

const BUTTON_SIZE := Vector2(620.0, 52.0)
const ENDLESS_DESCRIPTION := "Une route sans fin et de la circulation. Chaque mètre rapporte, d'autant plus que tu roules vite. Gare-toi sur une place de parking pour encaisser : un accident te coûte une partie des gains."

var _bet_level: LevelData


func _ready() -> void:
	%BackButton.pressed.connect(SceneManager.change_scene.bind(SceneManager.MAIN_MENU))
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
	var button := Button.new()
	button.custom_minimum_size = BUTTON_SIZE
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.text = "%d. %s  —  %d m" % [index + 1, level.title, roundi(level.get_distance_m())]
	if GameState.best_times.has(index):
		button.text += "  —  record %s" % GameState.format_time(GameState.best_times[index])
	if level.track == null:
		button.disabled = true
		button.text += "  (pas de piste)"
	elif not GameState.is_unlocked(index):
		button.disabled = true
		button.text += "  (verrouillée)"
	elif not GameState.can_afford(level):
		button.disabled = true
		button.text += "  (mise min %s)" % GameState.format_money(level.min_bet)
	button.pressed.connect(_open_bet.bind(index))
	button.focus_entered.connect(_show_description.bind(level))
	button.mouse_entered.connect(_show_description.bind(level))
	return button


func _make_endless_button() -> Button:
	var button := Button.new()
	button.custom_minimum_size = BUTTON_SIZE
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.text = "∞  Course infinie"
	if GameState.best_endless_score > 0:
		button.text += "  —  record %s pts" % GameState.format_number(GameState.best_endless_score)
	button.pressed.connect(_start_endless)
	button.focus_entered.connect(func() -> void: %Description.text = ENDLESS_DESCRIPTION)
	button.mouse_entered.connect(func() -> void: %Description.text = ENDLESS_DESCRIPTION)
	return button


func _show_description(level: LevelData) -> void:
	var challenge: String
	if level.opponent:
		challenge = "Adversaire : %s" % level.opponent.display_name
	else:
		challenge = "Contre-la-montre : %s à battre" % GameState.format_time(level.target_time)
	challenge += "  —  mise de %s à %s" % [GameState.format_money(level.min_bet), GameState.format_money(level.max_bet)]
	%Description.text = "%s\n%s" % [level.description, challenge]


func _open_bet(index: int) -> void:
	GameState.current_level_index = index
	_bet_level = GameState.levels[index]
	%LevelList.hide()
	%BackButton.hide()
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
	GameState.endless_mode = false
	SceneManager.change_scene(SceneManager.RACE)


func _start_endless() -> void:
	GameState.endless_mode = true
	SceneManager.change_scene(SceneManager.RACE)
