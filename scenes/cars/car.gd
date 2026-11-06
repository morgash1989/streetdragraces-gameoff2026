class_name Car
extends LaneVehicle
## Voiture de course, modèle arcade : moteur, boîte de vitesses et changement de voie.
## Pilotée par un nœud enfant (PlayerInput ou AIDriver) qui remplit throttle et brake
## à chaque frame et appelle shift_up(), shift_down() et change_lane().

enum Feedback { PERFECT_SHIFT, GOOD_SHIFT, EARLY_SHIFT, LATE_SHIFT, PERFECT_LAUNCH, WHEELSPIN, BOG }

signal feedback(kind: Feedback)

## Temps sans puissance pendant un passage de rapport (s), selon sa qualité.
const PERFECT_SHIFT_TIME := 0.1
const GOOD_SHIFT_TIME := 0.2
const BAD_SHIFT_TIME := 0.3
## Sous la zone parfaite, marge (tr/min) qui compte encore comme un « bien ».
const GOOD_SHIFT_MARGIN := 800.0
## Montée / descente du régime moteur à vide avant le départ (tr/min par seconde).
const FREE_REV_UP := 6000.0
const FREE_REV_DOWN := 4000.0
const BRAKE_DECEL := 12.0  # m/s²
const COAST_DECEL := 0.5  # m/s², quand on lâche l'accélérateur

var data: CarData

# Entrées, remplies par le pilote à chaque frame physique.
var throttle := 0.0
var brake := 0.0

var gear := 0  ## Index du rapport engagé (0 = 1ère).
var rpm := 0.0
var launched := false
var finished := false

var _shift_timer := 0.0
var _power_mult := 1.0
var _power_timer := 0.0

@onready var _body: Sprite2D = $Visual/body
@onready var _brake_lights: Node2D = $Visual/Braking


func setup(car_data: CarData, track: Road, start_lane: int) -> void:
	data = car_data
	rpm = data.idle_rpm
	_place(track, start_lane, 0.0)
	_body.self_modulate = data.color

func _physics_process(delta: float) -> void:
	if data == null:
		return
	if finished:
		throttle = 0.0
		brake = 0.5
	if launched:
		_drive(delta)
	else:
		_free_rev(delta)
	_follow_lane(delta)
	_brake_lights.visible = brake > 0.0


## Appelé au « GO ! » : la qualité du départ dépend du régime à cet instant.
func launch() -> void:
	launched = true
	if rpm > data.launch_max_rpm:
		_set_power(0.6, 0.8)
		feedback.emit(Feedback.WHEELSPIN)
	elif rpm >= data.launch_min_rpm:
		_set_power(1.3, 0.8)
		feedback.emit(Feedback.PERFECT_LAUNCH)
	else:
		_set_power(0.75, 0.6)
		feedback.emit(Feedback.BOG)


func finish() -> void:
	finished = true


## Choc avec la circulation : arrêt net, la voiture reste figée telle quelle (pas même la fin
## d'un changement de voie) pour qu'on voie l'accident.
func crash() -> void:
	finished = true
	speed = 0.0
	set_physics_process(false)


func shift_up() -> void:
	if not launched or finished or _shift_timer > 0.0 or gear >= data.gear_count() - 1:
		return
	var kind: Feedback
	if rpm > data.perfect_shift_max_rpm:
		kind = Feedback.LATE_SHIFT
		_shift_timer = BAD_SHIFT_TIME
	elif rpm >= data.perfect_shift_min_rpm:
		kind = Feedback.PERFECT_SHIFT
		_shift_timer = PERFECT_SHIFT_TIME
		_set_power(1.2, 0.6)
	elif rpm >= data.perfect_shift_min_rpm - GOOD_SHIFT_MARGIN:
		kind = Feedback.GOOD_SHIFT
		_shift_timer = GOOD_SHIFT_TIME
	else:
		kind = Feedback.EARLY_SHIFT
		_shift_timer = BAD_SHIFT_TIME
	gear += 1
	feedback.emit(kind)


func shift_down() -> void:
	if not launched or finished or _shift_timer > 0.0 or gear == 0:
		return
	# Refusé si le moteur dépasserait le régime max dans le rapport inférieur.
	if speed > data.top_speed(gear - 1):
		return
	gear -= 1
	_shift_timer = BAD_SHIFT_TIME


func change_lane(direction: int) -> void:
	if launched and not finished:
		_switch_lane(direction)


func _free_rev(delta: float) -> void:
	var target := lerpf(data.idle_rpm, data.max_rpm, throttle)
	var rate := FREE_REV_UP if target > rpm else FREE_REV_DOWN
	rpm = move_toward(rpm, target, rate * delta)


func _drive(delta: float) -> void:
	_shift_timer = maxf(_shift_timer - delta, 0.0)
	_power_timer -= delta
	if _power_timer <= 0.0:
		_power_mult = 1.0

	rpm = maxf(data.idle_rpm, speed / data.top_speed(gear) * data.max_rpm)
	var accel := 0.0
	if rpm >= data.max_rpm:
		# Rupteur : plus de puissance, l'aiguille rebondit.
		rpm = data.max_rpm - randf() * 150.0
	elif _shift_timer == 0.0:
		accel = data.engine_accel * data.gear_factor(gear) * data.torque_at(rpm) * throttle * _power_mult
	accel -= data.drag * speed * speed + BRAKE_DECEL * brake
	if throttle == 0.0:
		accel -= COAST_DECEL
	speed = maxf(speed + accel * delta, 0.0)
	distance += speed * delta


func _set_power(mult: float, duration: float) -> void:
	_power_mult = mult
	_power_timer = duration
