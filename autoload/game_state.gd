extends Node
## Progression, argent, sauvegarde et réglages. Autoload : GameState.
## Économie : les courses contre adversaire se jouent sur une mise (GameState.bet), prise au
## « GO ! » et rendue doublée en cas de victoire. La course infinie rapporte de l'argent selon
## la distance et la vitesse, pour se refaire. L'argent s'investit au garage (UpgradeData) :
## chaque course gagnée ouvre un niveau d'amélioration de plus à l'achat.
## Mode circulation (courses avec mise déjà gagnées une fois) : victoire = mise triplée,
## arrivée perdue = moitié de la mise rendue (TRAFFIC_FINISH_REFUND), accident = course et mise
## perdues.

const SAVE_PATH := "user://save.cfg"
## Argent d'une nouvelle partie : rien, il se gagne d'abord en course infinie.
const STARTING_MONEY := 0
## Mode circulation : la mise est multipliée par ça en cas de victoire (×2 sans circulation).
const TRAFFIC_WIN_MULTIPLIER := 3
## Mode circulation : part de la mise rendue quand on finit la course sans la gagner.
const TRAFFIC_FINISH_REFUND := 0.5

var levels: Array[LevelData] = [
	preload("res://data/levels/level_01.tres"),
	preload("res://data/levels/level_02.tres"),
	preload("res://data/levels/level_03.tres"),
	preload("res://data/levels/level_04.tres"),
	preload("res://data/levels/level_05.tres"),
]
## Voiture du joueur sans améliorations. En course, utiliser get_player_car().
var player_car: CarData = preload("res://data/cars/player.tres")
## Améliorations vendues au garage, dans l'ordre d'affichage.
var upgrades: Array[UpgradeData] = [
	preload("res://data/upgrades/weight.tres"),
	preload("res://data/upgrades/gearbox.tres"),
	preload("res://data/upgrades/clutch.tres"),
]

var current_level_index := 0
## Course infinie : route tirée au hasard, sans adversaire ni arrivée.
var endless_mode := false
## Course contre adversaire avec circulation. Choisi dans level_select avec la mise.
var traffic_mode := false
var unlocked_count := 1
var best_times := {}  # index de course -> meilleur temps (s)
var best_endless_score := 0
## Index des courses gagnées au moins une fois.
var won_levels: Array[int] = []
## Niveau acheté de chaque amélioration : id -> niveau (absente = 0).
var upgrade_levels := {}
var money := STARTING_MONEY
## Mise choisie pour la course en cours, prise par take_bet().
var bet := 0
## Rempli par la course, lu par l'écran de résultats.
var last_result := {}

var master_volume := 1.0
var fullscreen := false
## Aide à la conduite : la voiture du joueur se réaligne quand la direction est au neutre.
var steering_assist := true
## Langue choisie dans les options (code de locale), "" = celle du système (get_language()).
var language := ""


func _ready() -> void:
	_load_translations()
	load_game()
	apply_settings()


## Les textes du jeu sont écrits en français, qui sert de clé : locale/en.po les traduit en
## anglais. Le français a quand même besoin de sa traduction (chaque texte vers lui-même) :
## sans elle, Godot prendrait la langue de repli du projet, l'anglais.
func _load_translations() -> void:
	var english: Translation = preload("res://locale/en.po")
	var french := Translation.new()
	french.locale = "fr"
	for message in english.get_message_list():
		french.add_message(message, message)
	TranslationServer.add_translation(english)
	TranslationServer.add_translation(french)


## Langue affichée : celle choisie, sinon le français si le système est en français,
## sinon l'anglais.
func get_language() -> String:
	if language != "":
		return language
	return "fr" if OS.get_locale_language() == "fr" else "en"


func current_level() -> LevelData:
	return levels[clampi(current_level_index, 0, levels.size() - 1)]


func has_next_level() -> bool:
	return current_level_index + 1 < levels.size()


func is_unlocked(index: int) -> bool:
	return index < unlocked_count


func can_afford(level: LevelData) -> bool:
	return not level.has_bet() or money >= level.min_bet


## Mise max possible pour cette course avec l'argent actuel.
func max_bet(level: LevelData) -> int:
	return mini(level.max_bet, money)


## Prend la mise au départ. Abandonner ou recommencer ensuite la fait perdre.
## Sans adversaire, il n'y a pas de mise.
func take_bet() -> void:
	bet = clampi(bet, 0, money) if current_level().has_bet() else 0
	money -= bet
	save_game()


## Le mode circulation de la course `index` est ouvert : course avec mise, déjà gagnée.
func has_traffic_mode(index: int) -> bool:
	return index >= 0 and index < levels.size() and levels[index].has_bet() and won_levels.has(index)


## player_time < 0 : le joueur n'a pas fini (accident en mode circulation, crashed = true).
func register_result(player_time: float, opponent_time: float, won: bool, crashed := false) -> void:
	var finished := player_time >= 0.0
	var previous_best: float = best_times.get(current_level_index, INF)
	var new_record := finished and player_time < previous_best
	if new_record:
		best_times[current_level_index] = player_time
	var traffic := traffic_mode and current_level().has_bet()
	var payout := 0
	if won:
		payout = bet * (TRAFFIC_WIN_MULTIPLIER if traffic else 2)
		if not won_levels.has(current_level_index):
			won_levels.append(current_level_index)
		if has_next_level():
			unlocked_count = maxi(unlocked_count, current_level_index + 2)
	elif traffic and finished:
		payout = floori(bet * TRAFFIC_FINISH_REFUND)
	money += payout
	var best: float = minf(player_time, previous_best) if finished else previous_best
	last_result = {
		"won": won,
		"crashed": crashed,
		"traffic": traffic,
		"player_time": player_time,
		"opponent_time": opponent_time,
		"best_time": best if best < INF else -1.0,
		"new_record": new_record,
		"bet": bet,
		"gain": payout - bet,
	}
	save_game()


## crash_loss : gains perdus dans l'accident, 0 si la course finit sur une place de parking.
func register_endless_result(points: int, distance: float, earnings: int, crash_loss: int, crashed: bool) -> void:
	var new_record := points > best_endless_score
	best_endless_score = maxi(best_endless_score, points)
	money += earnings
	last_result = {
		"crashed": crashed,
		"points": points,
		"distance": distance,
		"earnings": earnings,
		"crash_loss": crash_loss,
		"best_score": best_endless_score,
		"new_record": new_record,
	}
	save_game()


## Voiture du joueur avec ses améliorations : une copie, la voiture de base ne change pas.
func get_player_car() -> CarData:
	var car: CarData = player_car.duplicate()
	for upgrade in upgrades:
		upgrade.apply(car, upgrade_level(upgrade))
	return car


func upgrade_level(upgrade: UpgradeData) -> int:
	return upgrade_levels.get(upgrade.id, 0)


## Niveau max achetable de chaque amélioration : 1 au départ, +1 par course gagnée.
func upgrade_cap() -> int:
	return 1 + won_levels.size()


## Vrai si le niveau suivant existe, est ouvert par les victoires et si l'argent suffit.
func can_buy_upgrade(upgrade: UpgradeData) -> bool:
	var level := upgrade_level(upgrade)
	return level < upgrade.max_level() and upgrade.next_level_number(level) <= upgrade_cap() and money >= upgrade.next_cost(level)


func buy_upgrade(upgrade: UpgradeData) -> bool:
	if not can_buy_upgrade(upgrade):
		return false
	var level := upgrade_level(upgrade)
	money -= upgrade.next_cost(level)
	upgrade_levels[upgrade.id] = level + 1
	save_game()
	return true


func apply_settings() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(master_volume))
	var mode := DisplayServer.window_get_mode()
	var is_fullscreen := mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	if is_fullscreen != fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
	if TranslationServer.get_locale() != get_language():
		TranslationServer.set_locale(get_language())


func save_game() -> void:
	var config := ConfigFile.new()
	config.set_value("progress", "unlocked_count", unlocked_count)
	config.set_value("progress", "best_times", best_times)
	config.set_value("progress", "best_endless_score", best_endless_score)
	config.set_value("progress", "money", money)
	config.set_value("progress", "won_levels", won_levels)
	config.set_value("garage", "upgrade_levels", upgrade_levels)
	config.set_value("settings", "master_volume", master_volume)
	config.set_value("settings", "fullscreen", fullscreen)
	config.set_value("settings", "steering_assist", steering_assist)
	config.set_value("settings", "language", language)
	config.save(SAVE_PATH)


func load_game() -> void:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return
	unlocked_count = config.get_value("progress", "unlocked_count", 1)
	best_times = config.get_value("progress", "best_times", {})
	best_endless_score = config.get_value("progress", "best_endless_score", 0)
	money = config.get_value("progress", "money", STARTING_MONEY)
	# Sauvegarde d'avant le garage : chaque course débloquée suit une course gagnée.
	won_levels.assign(config.get_value("progress", "won_levels", range(unlocked_count - 1)))
	upgrade_levels = config.get_value("garage", "upgrade_levels", {})
	master_volume = config.get_value("settings", "master_volume", 1.0)
	fullscreen = config.get_value("settings", "fullscreen", false)
	steering_assist = config.get_value("settings", "steering_assist", true)
	language = config.get_value("settings", "language", "")


static func format_time(seconds: float) -> String:
	return "%.3f s" % seconds


## « 12 345 $ » en français, « $12,345 » en anglais (format traduit dans locale/).
static func format_money(amount: int) -> String:
	return TranslationServer.translate("%s $") % format_number(amount)


## Entier avec un séparateur tous les trois chiffres : une espace en français, une virgule
## sinon.
static func format_number(value: int) -> String:
	var separator := " " if TranslationServer.get_locale().begins_with("fr") else ","
	var digits := str(absi(value))
	var text := ""
	while digits.length() > 3:
		text = separator + digits.right(3) + text
		digits = digits.left(-3)
	return ("-" if value < 0 else "") + digits + text
