extends Node
## Progression, argent, sauvegarde et réglages. Autoload : GameState.
## Économie : les courses contre adversaire se jouent sur une mise (GameState.bet), prise au
## « GO ! » et rendue doublée en cas de victoire. La course infinie rapporte de l'argent selon
## la distance et la vitesse, pour se refaire.

const SAVE_PATH := "user://save.cfg"
const STARTING_MONEY := 300

var levels: Array[LevelData] = [
	preload("res://data/levels/level_01.tres"),
	preload("res://data/levels/level_02.tres"),
	preload("res://data/levels/level_03.tres"),
	preload("res://data/levels/level_04.tres"),
	preload("res://data/levels/level_05.tres"),
]
var player_car: CarData = preload("res://data/cars/player.tres")

var current_level_index := 0
## Course infinie : route tirée au hasard, sans adversaire ni arrivée.
var endless_mode := false
var unlocked_count := 1
var best_times := {}  # index de course -> meilleur temps (s)
var best_endless_score := 0
var money := STARTING_MONEY
## Mise choisie pour la course en cours, prise par take_bet().
var bet := 0
## Rempli par la course, lu par l'écran de résultats.
var last_result := {}

var master_volume := 1.0
var fullscreen := false


func _ready() -> void:
	load_game()
	apply_settings()


func current_level() -> LevelData:
	return levels[clampi(current_level_index, 0, levels.size() - 1)]


func has_next_level() -> bool:
	return current_level_index + 1 < levels.size()


func is_unlocked(index: int) -> bool:
	return index < unlocked_count


func can_afford(level: LevelData) -> bool:
	return money >= level.min_bet


## Mise max possible pour cette course avec l'argent actuel.
func max_bet(level: LevelData) -> int:
	return mini(level.max_bet, money)


## Prend la mise au départ. Abandonner ou recommencer ensuite la fait perdre.
func take_bet() -> void:
	bet = clampi(bet, 0, money)
	money -= bet
	save_game()


func register_result(player_time: float, opponent_time: float, won: bool) -> void:
	var previous_best: float = best_times.get(current_level_index, INF)
	var new_record := player_time < previous_best
	if new_record:
		best_times[current_level_index] = player_time
	if won:
		money += bet * 2
		# TODO : débloquer une partie des améliorations de la voiture.
		if has_next_level():
			unlocked_count = maxi(unlocked_count, current_level_index + 2)
	last_result = {
		"won": won,
		"player_time": player_time,
		"opponent_time": opponent_time,
		"best_time": minf(player_time, previous_best),
		"new_record": new_record,
		"bet": bet,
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


func apply_settings() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(master_volume))
	var mode := DisplayServer.window_get_mode()
	var is_fullscreen := mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	if is_fullscreen != fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)


func save_game() -> void:
	var config := ConfigFile.new()
	config.set_value("progress", "unlocked_count", unlocked_count)
	config.set_value("progress", "best_times", best_times)
	config.set_value("progress", "best_endless_score", best_endless_score)
	config.set_value("progress", "money", money)
	config.set_value("settings", "master_volume", master_volume)
	config.set_value("settings", "fullscreen", fullscreen)
	config.save(SAVE_PATH)


func load_game() -> void:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return
	unlocked_count = config.get_value("progress", "unlocked_count", 1)
	best_times = config.get_value("progress", "best_times", {})
	best_endless_score = config.get_value("progress", "best_endless_score", 0)
	money = config.get_value("progress", "money", STARTING_MONEY)
	master_volume = config.get_value("settings", "master_volume", 1.0)
	fullscreen = config.get_value("settings", "fullscreen", false)


static func format_time(seconds: float) -> String:
	return "%.3f s" % seconds


## « 12 345 $ »
static func format_money(amount: int) -> String:
	return "%s $" % format_number(amount)


## Entier avec une espace tous les trois chiffres.
static func format_number(value: int) -> String:
	var digits := str(absi(value))
	var text := ""
	while digits.length() > 3:
		text = " " + digits.right(3) + text
		digits = digits.left(-3)
	return ("-" if value < 0 else "") + digits + text
