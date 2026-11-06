class_name EngineAudio
extends Node2D
## Sons de la voiture parente : moteur, passages de rapport, pétarades et crissement
## de pneus au départ. Le moteur mélange trois boucles enregistrées à des régimes
## différents ; chacune est accélérée ou ralentie (pitch) pour suivre le régime réel.

## Accélérateur relâché, le moteur est à ce volume relatif.
const IDLE_LOUDNESS := 0.45
## Réactivité du volume à l'accélérateur (plus grand = plus rapide).
const THROTTLE_SMOOTHING := 10.0
## Pétarades au rupteur, en moyenne par seconde.
const LIMITER_POPS_PER_SECOND := 5.0
## Lâcher l'accélérateur au-dessus de ce régime fait pétarader l'échappement.
const LIFT_POP_MIN_RPM := 4500.0
const MAX_QUEUED_POPS := 4
const SILENT_DB := -80.0

## Boucles moteur, du bas au haut régime.
@export var engine_streams: Array[AudioStream] = [
	preload("res://audio/engine/engine_low.wav"),
	preload("res://audio/engine/engine_mid.wav"),
	preload("res://audio/engine/engine_high.wav"),
]
## Régime (tr/min) auquel chaque boucle a été enregistrée. Une valeur par boucle.
@export var engine_rpms := PackedFloat32Array([1500.0, 3500.0, 6000.0])
@export var shift_stream: AudioStream = preload("res://audio/sfx/shift.wav")
@export var backfire_stream: AudioStream = preload("res://audio/sfx/backfire.wav")
@export var screech_stream: AudioStream = preload("res://audio/sfx/tire_screech.wav")
## Volume général de cette voiture (dB). Utile pour baisser l'adversaire.
@export var volume_db := 0.0

var _engine_players: Array[AudioStreamPlayer2D] = []
var _shift_player: AudioStreamPlayer2D
var _pop_player: AudioStreamPlayer2D
var _screech_player: AudioStreamPlayer2D
var _screech_tween: Tween
var _throttle := 0.0
var _previous_throttle := 0.0
var _last_gear := 0
var _pops_left := 0
var _pop_timer := 0.0

@onready var car: Car = get_parent()


func _ready() -> void:
	for stream in engine_streams:
		var player := _add_player(stream)
		player.volume_db = SILENT_DB
		player.play()
		_engine_players.append(player)
	_shift_player = _add_player(shift_stream)
	# Chaque pétarade a une hauteur et un volume un peu différents.
	var pops := AudioStreamRandomizer.new()
	pops.add_stream(0, backfire_stream)
	pops.random_pitch = 1.25
	pops.random_volume_offset_db = 3.0
	_pop_player = _add_player(pops)
	_pop_player.max_polyphony = 3
	_screech_player = _add_player(screech_stream)
	car.feedback.connect(_on_car_feedback)


func _process(delta: float) -> void:
	if car.data == null:
		return
	_throttle = lerpf(_throttle, car.throttle, minf(THROTTLE_SMOOTHING * delta, 1.0))
	_update_engine()
	_update_gear()
	_update_pops(delta)
	_previous_throttle = car.throttle


func _update_engine() -> void:
	var rpm := car.rpm
	var loudness := lerpf(IDLE_LOUDNESS, 1.0, _throttle) * lerpf(0.75, 1.0, rpm / car.data.max_rpm)
	for i in _engine_players.size():
		var player := _engine_players[i]
		player.pitch_scale = clampf(rpm / engine_rpms[i], 0.25, 4.0)
		player.volume_db = volume_db + linear_to_db(maxf(_layer_weight(i, rpm) * loudness, 0.0001))


## Poids de la boucle i au régime donné : fondu à puissance constante entre les
## deux boucles qui encadrent le régime.
func _layer_weight(i: int, rpm: float) -> float:
	var last := engine_rpms.size() - 1
	if rpm <= engine_rpms[0]:
		return 1.0 if i == 0 else 0.0
	if rpm >= engine_rpms[last]:
		return 1.0 if i == last else 0.0
	for j in last:
		if rpm <= engine_rpms[j + 1]:
			var t := inverse_lerp(engine_rpms[j], engine_rpms[j + 1], rpm)
			if i == j:
				return cos(t * PI / 2.0)
			if i == j + 1:
				return sin(t * PI / 2.0)
			return 0.0
	return 0.0


func _update_gear() -> void:
	if car.gear == _last_gear:
		return
	var up := car.gear > _last_gear
	_shift_player.volume_db = volume_db + (0.0 if up else -6.0)
	_shift_player.play()
	if up and randf() < 0.5:
		_queue_pops(1)
	_last_gear = car.gear


func _update_pops(delta: float) -> void:
	var lifted := car.throttle < 0.1 and _previous_throttle > 0.6
	if car.launched and lifted and car.rpm > LIFT_POP_MIN_RPM:
		_queue_pops(randi_range(2, 4))
	var at_limiter := car.throttle > 0.5 and car.rpm >= car.data.max_rpm - 200.0
	if at_limiter and randf() < LIMITER_POPS_PER_SECOND * delta:
		_queue_pops(1)

	if _pops_left > 0:
		_pop_timer -= delta
		if _pop_timer <= 0.0:
			_pop_player.volume_db = volume_db
			_pop_player.play()
			_pops_left -= 1
			_pop_timer = randf_range(0.06, 0.16)


func _queue_pops(count: int) -> void:
	_pops_left = mini(_pops_left + count, MAX_QUEUED_POPS)


func _on_car_feedback(kind: Car.Feedback) -> void:
	match kind:
		Car.Feedback.WHEELSPIN:
			_play_screech(0.0, 1.2)
		Car.Feedback.PERFECT_LAUNCH:
			_play_screech(-10.0, 0.4)


## Joue le crissement puis l'éteint en fondu au bout de duration secondes.
func _play_screech(db: float, duration: float) -> void:
	if _screech_tween:
		_screech_tween.kill()
	_screech_player.volume_db = volume_db + db
	_screech_player.play()
	_screech_tween = create_tween()
	_screech_tween.tween_interval(duration * 0.6)
	_screech_tween.tween_property(_screech_player, "volume_db", SILENT_DB, duration * 0.4)
	_screech_tween.tween_callback(_screech_player.stop)


func _add_player(stream: AudioStream) -> AudioStreamPlayer2D:
	var player := AudioStreamPlayer2D.new()
	player.stream = stream
	player.volume_db = volume_db
	add_child(player)
	return player
