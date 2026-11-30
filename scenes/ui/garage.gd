extends Control
## Garage : achat des améliorations de la voiture (GameState.upgrades), niveau par niveau.
## Un niveau s'achète avec l'argent de la course infinie et des mises, et n'est ouvert qu'après
## assez de victoires (GameState.upgrade_cap()). Un bouton par amélioration : l'activer
## achète le niveau suivant.

const BUTTON_SIZE := Vector2(620.0, 52.0)
const LOCK_ICON := preload("res://textures/ui/lock.svg")
const COLOR_BOUGHT := Color(0.3, 1.0, 0.4)
const COLOR_DENIED := Color(1.0, 0.35, 0.3)

var _buttons: Array[Button] = []
var _selected: UpgradeData


func _ready() -> void:
	%BackButton.pressed.connect(SceneManager.change_scene.bind(SceneManager.garage_back))
	for upgrade in GameState.upgrades:
		var button := Button.new()
		button.custom_minimum_size = BUTTON_SIZE
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		button.clip_text = true
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.pressed.connect(_on_upgrade_pressed.bind(upgrade))
		button.focus_entered.connect(_select.bind(upgrade))
		button.mouse_entered.connect(_select.bind(upgrade))
		%UpgradeList.add_child(button)
		_buttons.append(button)
	_refresh()
	if _buttons.is_empty():
		%BackButton.grab_focus()
	else:
		_buttons[0].grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		SceneManager.change_scene(SceneManager.garage_back)


func _refresh() -> void:
	%Money.text = tr("Argent : %s") % GameState.format_money(GameState.money)
	%Unlock.text = tr("Niveau max ouvert : %d  —  chaque course gagnée en ouvre un de plus") % GameState.upgrade_cap()
	for i in _buttons.size():
		var upgrade := GameState.upgrades[i]
		_buttons[i].text = _button_text(upgrade)
		_buttons[i].icon = LOCK_ICON if _is_locked(upgrade) else null
	if _selected:
		_select(_selected)


func _button_text(upgrade: UpgradeData) -> String:
	var level := GameState.upgrade_level(upgrade)
	var pips := "■".repeat(level) + "□".repeat(upgrade.max_level() - level)
	var text := "%s  %s  —  " % [tr(upgrade.display_name), pips]
	if level >= upgrade.max_level():
		return text + "MAX"
	return text + GameState.format_money(upgrade.next_cost(level))


## Le niveau suivant existe mais les victoires ne l'ouvrent pas encore.
func _is_locked(upgrade: UpgradeData) -> bool:
	var level := GameState.upgrade_level(upgrade)
	return level < upgrade.max_level() and upgrade.next_level_number(level) > GameState.upgrade_cap()


func _select(upgrade: UpgradeData) -> void:
	_selected = upgrade
	var level := GameState.upgrade_level(upgrade)
	var base := GameState.player_car
	var lines := PackedStringArray([tr(upgrade.description), ""])
	var last := upgrade.level_number(upgrade.max_level())
	if level > 0:
		lines.append(tr("Niveau %d / %d") % [upgrade.level_number(level), last])
	else:
		lines.append(tr("Pas encore installé (niveau max %d)") % last)
	if level >= upgrade.max_level():
		lines.append(upgrade.describe(base, level))
		lines.append(tr("Amélioration au maximum."))
	else:
		var next := upgrade.next_level_number(level)
		lines.append(tr("Actuel : %s") % upgrade.describe(base, level))
		lines.append(tr("Niveau %d : %s") % [next, upgrade.describe(base, level + 1)])
		var cost := upgrade.next_cost(level)
		if next > GameState.upgrade_cap():
			lines.append(tr("Verrouillé : gagne encore %d course(s) pour ouvrir le niveau %d.") % [next - GameState.upgrade_cap(), next])
		elif GameState.money < cost:
			lines.append(tr("Il te manque %s.") % GameState.format_money(cost - GameState.money))
		else:
			lines.append(tr("Niveau suivant : %s.") % GameState.format_money(cost))
	%Description.text = "\n".join(lines)


func _on_upgrade_pressed(upgrade: UpgradeData) -> void:
	var level := GameState.upgrade_level(upgrade)
	if GameState.buy_upgrade(upgrade):
		_refresh()
		%Feedback.text = tr("%s niveau %d installé !") % [tr(upgrade.display_name), level + 1]
		%Feedback.modulate = COLOR_BOUGHT
	else:
		# La raison est déjà dans la description.
		%Feedback.text = tr("Achat impossible.")
		%Feedback.modulate = COLOR_DENIED
