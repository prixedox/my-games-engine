class_name CarSleeper
extends Node
## Puts empty cars far from the target to sleep: out of the physics world and
## not drawn. Driven cars (traffic, police, the player's) never sleep.
## Nearer, an empty car standing still is frozen (static: still solid, still drawn), because a
## sleeping VehicleBody3D keeps casting its wheel rays every tick (~70 µs a car); it thaws when
## a moving car comes within WAKE_RADIUS, before it could be hit, or when someone gets in.

## A car at 40 m/s covers this in about a quarter of a second.
const WAKE_RADIUS := 12.0

var _cars: Node3D
## Cars near any of these stay awake (co-op: each player).
var _targets: Array[Node3D] = []


func setup(cars: Node3D, target: Node3D) -> void:
	_cars = cars
	_targets = [target]


## Also keeps the cars round `target` awake: a second player in co-op.
func add_target(target: Node3D) -> void:
	if not target in _targets:
		_targets.append(target)


func remove_target(target: Node3D) -> void:
	_targets.erase(target)


func _physics_process(_delta: float) -> void:
	var spots: Array[Vector2] = []
	for t in _targets:
		if is_instance_valid(t):
			spots.append(_flat(t.global_position))
	if spots.is_empty():
		return
	var moving: Array[Vector2] = []
	for car: Car in get_tree().get_nodes_in_group(Car.GROUP):
		if not car.freeze and not car.sleeping and car.can_process():
			moving.append(_flat(car.global_position))
	for car: Car in _cars.get_children():
		if car.parked:
			continue
		var at := _flat(car.global_position)
		var d := INF
		for xz in spots:
			d = minf(d, xz.distance_to(at))
		# The streamer's radii, so a car sleeps and wakes with the cells around it.
		if d > WorldStreamer.UNLOAD_RADIUS and not car.occupied:
			car.process_mode = Node.PROCESS_MODE_DISABLED
			car.visible = false
		elif d <= WorldStreamer.LOAD_RADIUS:
			car.process_mode = Node.PROCESS_MODE_INHERIT
			car.visible = true
		_rest(car, moving)


## Freezes `car` while it is empty, asleep and clear of every moving car; thaws it otherwise.
## Only a freeze this node made is undone: a game's own freeze (a network copy) is left alone.
func _rest(car: Car, moving: Array[Vector2]) -> void:
	var at := _flat(car.global_position)
	var near := moving.any(func(p: Vector2) -> bool: return p.distance_to(at) < WAKE_RADIUS)
	if car.resting:
		if car.occupied or near or not car.freeze:
			car.resting = false
			car.freeze = false
	elif not car.freeze and not car.occupied and car.sleeping and not near:
		car.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		car.freeze = true
		car.resting = true


static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)
