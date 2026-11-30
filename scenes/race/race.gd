extends Node2D
## Course : prépare la route et les voitures depuis la course choisie dans GameState, ou une
## route infinie si GameState.endless_mode. Gère le compte à rebours et la fin de course, puis
## envoie vers l'écran de résultats.
## - Contre adversaire : la mise est prise au « GO ! », la course finit à la ligne d'arrivée.
##   Avec GameState.traffic_mode, circulation en sens inverse seulement (l'IA adverse ne sait
##   pas éviter un véhicule sur sa voie) : un accident fait perdre la course et la mise.
## - Course infinie : circulation, score selon la vitesse. Finit en s'arrêtant sur une place
##   de parking (ParkingSpot) ou dans un accident, qui coûte une partie des gains.
## Un accident, c'est un choc avec un véhicule civil au-delà de crash_speed_kmh ; en dessous,
## c'est un frottement sans conséquence. Les obstacles et les murs ne causent jamais d'accident.

enum State { COUNTDOWN, RACING, FINISHED }

## La caméra regarde devant le joueur : il est affiché dans le bas de l'écran, à cette
## distance sous le centre (px d'écran, donc la même quel que soit le zoom).
const CAMERA_LEAD := 220.0
## Vitesse à laquelle le zoom rejoint sa valeur visée (par s) : il suit la vitesse sans à-coups.
const ZOOM_RATE := 3.0
const RESULTS_DELAY := 2.5
## L'adversaire est un peu moins fort pour que le joueur entende surtout son moteur.
const OPPONENT_VOLUME_DB := -4.0
const COLOR_WIN := Color(0.3, 1.0, 0.4)
const COLOR_LOSE := Color(1.0, 0.35, 0.3)
## Connecteur de la première tuile en course infinie.
const ENDLESS_START := &"2v"
## Sous cette vitesse (m/s), la voiture est considérée à l'arrêt sur une place de parking.
const PARKED_SPEED := 0.3
const COLOR_SCRAPE := Color(1.0, 0.7, 0.2)

signal _crash_confirmed

## Variation de vitesse du joueur, dans un choc avec un véhicule civil, à partir de laquelle
## c'est un accident (km/h).
@export var crash_speed_kmh := 15.0
## Zoom de la caméra à l'arrêt, puis à zoom_fast_kmh et au-delà. Entre les deux, il suit la vitesse.
@export var zoom_stopped := 1.1
@export var zoom_fast := 0.4
@export var zoom_fast_kmh := 100.0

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
## Course infinie, ou course contre adversaire en mode circulation. Démarrée au « GO ! ».
var _with_traffic := false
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
	# Voies de départ : la voie montante la plus proche du centre, et celle à sa gauche
	# (en sens inverse sur une route à deux voies). Seul, le joueur part sur la voie montante.
	var right_lane := road.nearest_lane(0.0, 0.0, RoadTile.Way.UP)
	var left_lane := road.next_lane(right_lane, -1, 0.0)
	var has_opponent := level != null and level.opponent != null
	player.setup(GameState.get_player_car(), road, left_lane if has_opponent else right_lane)
	if has_opponent:
		opponent.setup(level.opponent, road, right_lane)
		$Opponent/AIDriver.skill = level.opponent_skill
		$Opponent/EngineAudio.volume_db = OPPONENT_VOLUME_DB
	else:
		opponent.queue_free()
		opponent = null
	_with_traffic = level == null or (has_opponent and GameState.traffic_mode)
	if _with_traffic:
		if level:
			traffic.way = RoadTile.Way.DOWN
		# Différé : le signal part pendant l'étape physique, où on ne peut pas figer les corps.
		player.impact.connect(_on_player_impact, CONNECT_DEFERRED)
	hud.setup(player, opponent, road.finish_distance)
	_hitbox_overlay.z_index = 100
	_hitbox_overlay.draw.connect(_draw_hitboxes)
	add_child(_hitbox_overlay)
	camera.zoom = Vector2.ONE * _target_zoom()
	_update_camera(0.0)
	countdown.go.connect(_on_go)
	countdown.start()


func _process(delta: float) -> void:
	_update_camera(delta)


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
	# Pas avant le départ : un civil arrivé pendant le compte à rebours bloquerait le joueur.
	if _with_traffic:
		traffic.start(road, player)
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
	hud.show_message(tr("VICTOIRE !") if won else tr("PERDU..."), COLOR_WIN if won else COLOR_LOSE, RESULTS_DELAY)
	await get_tree().create_timer(RESULTS_DELAY, false).timeout
	# Enregistré après le délai pour avoir le temps de l'adversaire s'il arrive juste après.
	GameState.register_result(player_time, opponent_time, won)
	SceneManager.change_scene(SceneManager.RESULTS)


func _update_endless() -> void:
	# Seule l'avancée compte : reculer ne rapporte rien et ne retire rien.
	var advance := player.distance - _last_distance
	if advance > 0.0:
		score.add_distance(advance, maxf(player.speed, 0.0))
		_last_distance = player.distance
	hud.set_score(score.points, score.multiplier)
	if absf(player.speed) < PARKED_SPEED and _is_parked():
		_end_endless(false)


func _on_player_impact(other: Node, delta_v: float) -> void:
	if state != State.RACING or not other is TrafficCar:
		return
	if delta_v * 3.6 < crash_speed_kmh:
		hud.show_message(tr("FROTTEMENT"), COLOR_SCRAPE)
		return
	_crashed = [player, other]
	other.crash()
	player.crash()
	if level:
		_lose_by_crash()
	else:
		_end_endless(true)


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
		await _show_crash(tr("ACCIDENT !  +%s") % GameState.format_money(earnings))
	else:
		hud.show_message(tr("GARÉ !  +%s") % GameState.format_money(earnings), COLOR_WIN, RESULTS_DELAY)
		await get_tree().create_timer(RESULTS_DELAY, false).timeout
	var crash_loss := score.earnings(false) - earnings
	GameState.register_endless_result(floori(score.points), player.distance, earnings, crash_loss, crashed)
	SceneManager.change_scene(SceneManager.RESULTS)


## Course contre adversaire en mode circulation : un accident fait perdre la course et la mise.
func _lose_by_crash() -> void:
	state = State.FINISHED
	await _show_crash(tr("ACCIDENT !  Course perdue"))
	GameState.register_result(-1.0, opponent_time, false, true)
	SceneManager.change_scene(SceneManager.RESULTS)


## La scène reste figée, zones de collision affichées, jusqu'à Entrée : on peut regarder
## l'accident. Désactivés, les autres civils sortent de la simulation et restent en place.
func _show_crash(text: String) -> void:
	traffic.process_mode = Node.PROCESS_MODE_DISABLED
	_hitbox_overlay.queue_redraw()
	_waiting_crash_confirm = true
	hud.show_message("%s\n%s" % [text, tr("Entrée pour continuer")], COLOR_LOSE, INF)
	await _crash_confirmed


## Instant exact du passage de la ligne, interpolé dans la frame.
func _crossing_time(car: Car) -> float:
	var overshoot := car.distance - road.finish_distance
	return race_time - overshoot / maxf(car.speed, 0.01)


func _update_camera(delta: float) -> void:
	var zoom := lerpf(camera.zoom.y, _target_zoom(), 1.0 - exp(-ZOOM_RATE * delta))
	camera.zoom = Vector2(zoom, zoom)
	camera.position = Vector2(0.0, player.position.y - CAMERA_LEAD / zoom)


## Zoom visé à la vitesse actuelle du joueur (en avant comme en arrière).
func _target_zoom() -> float:
	var t := clampf(absf(player.speed) * 3.6 / zoom_fast_kmh, 0.0, 1.0)
	return lerpf(zoom_stopped, zoom_fast, t)


## Après un accident, zones de collision des deux véhicules en rouge transparent : la zone de
## contact apparaît plus foncée. Pour les voir en permanence : Débogage > Formes de collision visibles.
func _draw_hitboxes() -> void:
	var to_overlay := _hitbox_overlay.get_global_transform().affine_inverse()
	for vehicle in _crashed:
		for shape in vehicle.hitbox_shapes:
			_hitbox_overlay.draw_set_transform_matrix(to_overlay * shape.get_global_transform())
			shape.shape.draw(_hitbox_overlay.get_canvas_item(), Color(COLOR_LOSE, 0.5))
	_hitbox_overlay.draw_set_transform_matrix(Transform2D.IDENTITY)
