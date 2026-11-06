extends Node2D
## Course : prépare la route et les voitures depuis la course choisie dans GameState, ou une
## route infinie si GameState.endless_mode. Gère le compte à rebours et la fin de course, puis
## envoie vers l'écran de résultats.
## - Contre adversaire : la mise est prise au « GO ! », la course finit à la ligne d'arrivée.
## - Course infinie : circulation, score selon la vitesse. Finit en s'arrêtant sur une place
##   de parking (ParkingSpot) ou dans un accident, qui coûte une partie des gains.

enum State { COUNTDOWN, RACING, FINISHED }

const PLAYER_LANE := 0
const OPPONENT_LANE := 1
## La caméra regarde devant le joueur : il est affiché dans le bas de l'écran.
const CAMERA_LEAD := 200.0
const RESULTS_DELAY := 2.5
## L'adversaire est un peu moins fort pour que le joueur entende surtout son moteur.
const OPPONENT_VOLUME_DB := -4.0
const COLOR_WIN := Color(0.3, 1.0, 0.4)
const COLOR_LOSE := Color(1.0, 0.35, 0.3)
## Connecteur de la première tuile en course infinie.
const ENDLESS_START := &"2v"
## Sous cette vitesse (m/s), la voiture est considérée à l'arrêt sur une place de parking.
const PARKED_SPEED := 0.3

signal _crash_confirmed

var state := State.COUNTDOWN
## Course choisie. null en course infinie : pas d'adversaire ni d'arrivée.
var level: LevelData
var race_time := 0.0
var player_time := -1.0
var opponent_time := -1.0
var _last_distance := 0.0
## Les deux véhicules de l'accident : leurs zones de collision sont dessinées par-dessus la scène.
var _crashed: Array[LaneVehicle] = []
var _waiting_crash_confirm := false
var _hitbox_overlay := Node2D.new()

@onready var road: Road = $Road
@onready var traffic: Traffic = $Traffic
@onready var score: EndlessScore = $EndlessScore
@onready var player: Car = $Player
@onready var opponent: Car = $Opponent
@onready var camera: Camera2D = $Camera2D
@onready var hud: RaceHUD = $UI/HUD
@onready var countdown: Countdown = $UI/Countdown


func _ready() -> void:
	process_physics_priority = 1  # après les voitures, pour lire leur position à jour
	if GameState.endless_mode:
		road.build_endless(ENDLESS_START)
	else:
		level = GameState.current_level()
		road.build_track(level.track)
	player.setup(GameState.player_car, road, PLAYER_LANE)
	if level and level.opponent:
		opponent.setup(level.opponent, road, OPPONENT_LANE)
		$Opponent/AIDriver.skill = level.opponent_skill
		$Opponent/EngineAudio.volume_db = OPPONENT_VOLUME_DB
	else:
		opponent.queue_free()
		opponent = null
	if level == null:
		traffic.start(road, player)
	hud.setup(player, opponent, road.finish_distance)
	_hitbox_overlay.z_index = 100
	_hitbox_overlay.draw.connect(_draw_hitboxes)
	add_child(_hitbox_overlay)
	_update_camera()
	countdown.go.connect(_on_go)
	countdown.start()


func _process(_delta: float) -> void:
	_update_camera()


func _physics_process(delta: float) -> void:
	if state == State.COUNTDOWN:
		return
	race_time += delta
	if opponent and opponent_time < 0.0 and opponent.distance >= road.finish_distance:
		opponent_time = _crossing_time(opponent)
		opponent.finish()
	if state != State.RACING:
		return
	hud.set_time(race_time)
	if level == null:
		_update_endless()
	elif player.distance >= road.finish_distance:
		player_time = _crossing_time(player)
		player.finish()
		_finish_race()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart"):
		SceneManager.reload_scene()
	# Entrée seulement : Espace et le bouton A passent les rapports, on les presse par réflexe.
	elif _waiting_crash_confirm and event is InputEventKey and event.pressed and not event.echo \
			and (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER):
		_waiting_crash_confirm = false
		get_viewport().set_input_as_handled()
		_crash_confirmed.emit()


func _on_go() -> void:
	state = State.RACING
	if level:
		GameState.take_bet()
	player.launch()
	if opponent:
		opponent.launch()


func _finish_race() -> void:
	state = State.FINISHED
	hud.set_time(player_time)
	var won: bool
	if opponent:
		won = opponent_time < 0.0 or player_time <= opponent_time
	else:
		won = player_time <= level.target_time
	hud.show_message("VICTOIRE !" if won else "PERDU...", COLOR_WIN if won else COLOR_LOSE, RESULTS_DELAY)
	await get_tree().create_timer(RESULTS_DELAY, false).timeout
	# Enregistré après le délai pour avoir le temps de l'adversaire s'il arrive juste après.
	GameState.register_result(player_time, opponent_time, won)
	SceneManager.change_scene(SceneManager.RESULTS)


func _update_endless() -> void:
	score.add_distance(player.distance - _last_distance, player.speed)
	_last_distance = player.distance
	hud.set_score(score.points, score.multiplier)
	var other := traffic.hit(player)
	if other:
		_crashed = [player, other]
		other.crash()
		player.crash()
		_end_endless(true)
	elif player.speed < PARKED_SPEED and _is_parked():
		_end_endless(false)


func _is_parked() -> bool:
	for spot: ParkingSpot in get_tree().get_nodes_in_group(ParkingSpot.GROUP):
		if spot.contains(player.global_position):
			return true
	return false


func _end_endless(crashed: bool) -> void:
	state = State.FINISHED
	player.finish()
	var earnings := score.earnings(crashed)
	if crashed:
		# La scène reste figée, boîtes de collision affichées, jusqu'à Entrée : on peut regarder l'accident.
		traffic.process_mode = Node.PROCESS_MODE_DISABLED
		_hitbox_overlay.queue_redraw()
		_waiting_crash_confirm = true
		hud.show_message("ACCIDENT !  +%s\nEntrée pour continuer" % GameState.format_money(earnings), COLOR_LOSE, INF)
		await _crash_confirmed
	else:
		hud.show_message("GARÉ !  +%s" % GameState.format_money(earnings), COLOR_WIN, RESULTS_DELAY)
		await get_tree().create_timer(RESULTS_DELAY, false).timeout
	var crash_loss := score.earnings(false) - earnings
	GameState.register_endless_result(floori(score.points), player.distance, earnings, crash_loss, crashed)
	SceneManager.change_scene(SceneManager.RESULTS)


## Instant exact du passage de la ligne, interpolé dans la frame.
func _crossing_time(car: Car) -> float:
	var overshoot := car.distance - road.finish_distance
	return race_time - overshoot / maxf(car.speed, 0.01)


func _update_camera() -> void:
	camera.position = Vector2(0.0, player.position.y - CAMERA_LEAD)


## Après un accident, zones de collision des deux véhicules en rouge transparent : la zone de
## contact apparaît plus foncée. Pour les voir en permanence : Débogage > Formes de collision visibles.
func _draw_hitboxes() -> void:
	var to_overlay := _hitbox_overlay.get_global_transform().affine_inverse()
	for vehicle in _crashed:
		for shape in vehicle.hitbox_shapes:
			_hitbox_overlay.draw_set_transform_matrix(to_overlay * shape.get_global_transform())
			shape.shape.draw(_hitbox_overlay.get_canvas_item(), Color(COLOR_LOSE, 0.5))
	_hitbox_overlay.draw_set_transform_matrix(Transform2D.IDENTITY)
