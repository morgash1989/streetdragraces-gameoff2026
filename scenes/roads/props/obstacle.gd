class_name Obstacle
extends RigidBody2D
## Obstacle de trottoir (cone.tscn, trash_bin.tscn…), à poser dans une tuile. La voiture qui
## le percute ralentit selon sa masse (mass), sans jamais causer d'accident.
## Percuté, il est projeté sur le côté et ne touche plus rien pendant `knock_time`, le temps de
## « voler » : sinon une voiture bien droite le pousserait devant elle sur des centaines de mètres.

## Durée du vol (s).
@export var knock_time := 0.8
## Vitesse latérale (px/s) et rotation (rad/s) max données par le choc.
@export var knock_side_speed := 400.0
@export var knock_spin := 12.0


func _ready() -> void:
	mass = randi_range(50,500)
	rotation_degrees = randf_range(0,360)
	gravity_scale = 0.0
	contact_monitor = true
	max_contacts_reported = 2
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node) -> void:
	if body is LaneVehicle and collision_layer != 0:
		_knock.call_deferred()


func _knock() -> void:
	var layer := collision_layer
	var mask := collision_mask
	collision_layer = 0
	collision_mask = 0
	linear_velocity.x += randf_range(-1.0, 1.0) * knock_side_speed
	angular_velocity = randf_range(-1.0, 1.0) * knock_spin
	await get_tree().create_timer(knock_time, false).timeout
	collision_layer = layer
	collision_mask = mask
