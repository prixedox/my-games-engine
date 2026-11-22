class_name CarSleeper
extends Node
## Puts empty cars far from the target to sleep: out of the physics world and
## not drawn. Driven cars (traffic, police, the player's) never sleep.

var _cars: Node3D
var _target: Node3D


func setup(cars: Node3D, target: Node3D) -> void:
	_cars = cars
	_target = target


func _physics_process(_delta: float) -> void:
	if _target == null:
		return
	var xz := Vector2(_target.global_position.x, _target.global_position.z)
	for car: Car in _cars.get_children():
		var d := xz.distance_to(Vector2(car.global_position.x, car.global_position.z))
		# The streamer's radii, so a car sleeps and wakes with the cells around it.
		if d > WorldStreamer.UNLOAD_RADIUS and not car.occupied:
			car.process_mode = Node.PROCESS_MODE_DISABLED
			car.visible = false
		elif d <= WorldStreamer.LOAD_RADIUS:
			car.process_mode = Node.PROCESS_MODE_INHERIT
			car.visible = true
