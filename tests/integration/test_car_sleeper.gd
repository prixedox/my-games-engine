extends GutTest

var _cars: Node3D
var _sleeper: CarSleeper


func before_each() -> void:
	var world := Node3D.new()
	add_child_autofree(world)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	shape.shape = box
	shape.position.y = -0.5
	ground.add_child(shape)
	world.add_child(ground)
	_cars = Node3D.new()
	world.add_child(_cars)
	var target := Node3D.new()
	world.add_child(target)
	_sleeper = CarSleeper.new()
	world.add_child(_sleeper)
	_sleeper.setup(_cars, target)


func _parked(at: Vector3) -> Car:
	var car := CarBuilder.build(&"lidovka", 1)
	car.position = at + Vector3.UP * 0.6
	_cars.add_child(car)
	return car


func _settle(car: Car) -> void:
	for i in 600:
		if car.resting:
			return
		await wait_physics_frames(1)


func test_parked_car_freezes_once_still() -> void:
	var car := _parked(Vector3.ZERO)
	await _settle(car)
	assert_true(car.resting, "a still, empty car rests")
	assert_true(car.freeze)
	assert_eq(car.freeze_mode, RigidBody3D.FREEZE_MODE_STATIC, "a resting car stays solid")


func test_moving_car_thaws_it_before_reaching_it() -> void:
	var parked := _parked(Vector3.ZERO)
	await _settle(parked)
	var mover := CarBuilder.build(&"lidovka", 2)
	mover.position = Vector3(0, 0.6, 40)
	mover.occupied = true
	_cars.add_child(mover)
	await wait_physics_frames(2)
	mover.launch(Vector3(0, 0, -15))
	var thawed_at := INF
	for i in 300:
		await wait_physics_frames(1)
		if not parked.freeze:
			thawed_at = mover.global_position.distance_to(parked.global_position)
			break
	assert_lt(thawed_at, CarSleeper.WAKE_RADIUS + 1.0, "thaws when the mover comes near")
	assert_gt(thawed_at, 4.0, "thaws before the mover touches it")


func test_getting_in_thaws_it() -> void:
	var car := _parked(Vector3.ZERO)
	await _settle(car)
	car.occupied = true
	await wait_physics_frames(2)
	assert_false(car.freeze)
	assert_false(car.resting)


func test_a_freeze_the_game_made_is_left_alone() -> void:
	var car := _parked(Vector3.ZERO)
	car.freeze = true
	await wait_physics_frames(60)
	var mover := CarBuilder.build(&"lidovka", 2)
	mover.position = Vector3(3, 0.6, 6)
	mover.occupied = true
	_cars.add_child(mover)
	await wait_physics_frames(10)
	assert_true(car.freeze, "a game's freeze holds with a car near")
	assert_false(car.resting)


func test_a_second_target_keeps_the_cars_round_it_awake() -> void:
	var far := _parked(Vector3(WorldStreamer.UNLOAD_RADIUS + 50.0, 0, 0))
	await get_tree().physics_frame
	assert_false(far.visible, "asleep far from the only target")
	var second := Node3D.new()
	add_child_autofree(second)
	second.global_position = far.global_position
	_sleeper.add_target(second)
	await get_tree().physics_frame
	assert_true(far.visible, "awake beside the second target")
	_sleeper.remove_target(second)
	await get_tree().physics_frame
	assert_false(far.visible, "asleep again once that target leaves")
