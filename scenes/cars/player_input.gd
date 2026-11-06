class_name PlayerInput
extends Node
## Lit les actions de l'Input Map et pilote la voiture parente.

@onready var car: Car = get_parent()


func _ready() -> void:
	process_physics_priority = -1  # avant la voiture


func _physics_process(_delta: float) -> void:
	car.throttle = Input.get_action_strength("accelerate")
	car.brake = Input.get_action_strength("brake")
	if Input.is_action_just_pressed("shift_up"):
		car.shift_up()
	if Input.is_action_just_pressed("shift_down"):
		car.shift_down()
	if Input.is_action_just_pressed("lane_left"):
		car.change_lane(-1)
	if Input.is_action_just_pressed("lane_right"):
		car.change_lane(1)
