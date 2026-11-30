class_name PlayerInput
extends Node
## Lit les actions de l'Input Map et pilote la voiture parente. lane_left / lane_right
## braquent (analogique au stick, tant que la touche est enfoncée au clavier).
## Aide à la conduite (GameState.steering_assist) : direction au neutre, la voiture se
## réaligne d'elle-même dans le sens de la course (vers le haut).

## Braquage de l'aide selon l'écart d'angle avec le haut (par rad).
const ASSIST_STEER_GAIN := 4.0

@onready var car: Car = get_parent()


func _ready() -> void:
	process_physics_priority = -1  # avant la voiture


func _physics_process(_delta: float) -> void:
	car.throttle = Input.get_action_strength("accelerate")
	car.brake = Input.get_action_strength("brake")
	car.steer = Input.get_axis("lane_left", "lane_right")
	if car.steer == 0.0 and GameState.steering_assist:
		car.steer = _assist_steer()
	if Input.is_action_just_pressed("shift_up"):
		car.shift_up()
	if Input.is_action_just_pressed("shift_down"):
		car.shift_down()


## Braquage (-1..1) qui ramène la voiture vers le haut, inversé en marche arrière.
func _assist_steer() -> float:
	var reverse := -1.0 if car.speed < 0.0 else 1.0
	return clampf(angle_difference(car.rotation, 0.0) * ASSIST_STEER_GAIN, -1.0, 1.0) * reverse
