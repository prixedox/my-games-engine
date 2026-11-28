extends GutTest
## A motorbike: handles like a vehicle, banks into turns, is ridden through CarSeat, throws its rider
## in a crash and can be driven by traffic.

const KMH := 3.6

var _world: Node3D
var _cars: Node3D


func before_each() -> void:
	_world = Node3D.new()
	add_child_autofree(_world)
	var floor := StaticBody3D.new()
	floor.collision_layer = Layers.WORLD
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(2000, 1, 2000)
	shape.position.y = -0.5
	floor.add_child(shape)
	_world.add_child(floor)
	_cars = Node3D.new()
	_world.add_child(_cars)


func _bike(at := Vector3.ZERO) -> Car:
	var bike := CarBuilder.build(CarSpecs.BIKE, 1)
	_cars.add_child(bike)
	bike.global_position = at + Vector3.UP * 0.6
	return bike


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func test_spec_builds_a_two_wheeler() -> void:
	assert_eq(CarSpecs.validate(CarSpecs.get_spec(CarSpecs.BIKE)), "")
	var bike := _bike()
	assert_not_null(bike.lean, "frame and rider bank on a node of their own")
	var shown := bike.wheels.filter(func(w: VehicleWheel3D) -> bool: return w.get_node_or_null("Wheel") != null)
	assert_eq(shown.size(), 2, "two wheels drawn")
	assert_true(bike.doors.is_empty())
	var broken := CarSpecs.get_spec(CarSpecs.BIKE)
	broken.erase("seat")
	assert_string_contains(CarSpecs.validate(broken), "seat")


func test_accelerates_and_banks_into_a_turn_without_falling() -> void:
	var bike := _bike()
	bike.occupied = true
	await _ticks(60)
	var t50 := -1.0
	for i in 60 * 12:
		bike.set_controls(1.0, 0.0, 0.0, false)
		await get_tree().physics_frame
		if t50 < 0.0 and bike.forward_speed() * KMH >= 50.0:
			t50 = i / 60.0
		if bike.forward_speed() * KMH >= 60.0:
			break
	assert_gt(t50, 0.0, "reaches 50 km/h")
	var most_lean := 0.0
	for i in 240:
		bike.set_controls(0.5, 0.0, 1.0, false)
		await get_tree().physics_frame
		assert_gt(bike.global_basis.y.y, 0.5, "stays upright")
		most_lean = maxf(most_lean, bike.lean.rotation.z)
	# Steering left is positive; banking left turns the frame's top toward -X, a positive Z rotation.
	assert_gt(most_lean, 0.2, "banks into the left turn")
	assert_true(bike.global_transform.is_finite())


func _rider(bike: Car) -> CarSeat:
	var camera := FollowCamera.new()
	add_child_autofree(camera)
	var player := Player.new()
	player.camera_yaw_source = camera.yaw_pivot
	add_child_autofree(player)
	camera.follow(player)
	await _ticks(30)
	player.teleport(bike.door_point(Car.LEFT))
	var seat := CarSeat.new()
	add_child_autofree(seat)
	seat.setup(player, camera, _cars)
	await _ticks(2)
	seat.use()
	return seat


func test_ridden_through_car_seat() -> void:
	var bike := _bike()
	await _ticks(60)
	var seat := await _rider(bike)
	assert_eq(seat.car, bike, "got on")
	var rider := bike.seated(Car.LEFT)
	assert_not_null(rider)
	assert_eq(rider.get_parent(), bike.lean, "the rider banks with the bike")
	seat.use()
	await _ticks(2)
	assert_null(seat.car, "got off")


func test_a_crash_throws_the_rider_off() -> void:
	var wall := StaticBody3D.new()
	wall.collision_layer = Layers.WORLD
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(10, 3, 1)
	wall.add_child(shape)
	_world.add_child(wall)
	wall.global_position = Vector3(0, 1.5, -40)
	var bike := _bike()
	await _ticks(60)
	var seat := await _rider(bike)
	assert_eq(seat.car, bike)
	bike.launch(Vector3(0, 0, -15))
	var thrown := false
	for i in 300:
		await get_tree().physics_frame
		if seat.car == null:
			thrown = true
			break
	assert_true(thrown, "off the bike once it hits the wall")
	assert_true(seat._player.is_tumbling(), "and rolling on the road")


func test_traffic_rides_a_bike() -> void:
	var l := EstateLayout.new()
	l.size = Vector2(300, 60)
	l.roads.append({from = Vector2(0, 30), to = Vector2(300, 30), width = 9.0})
	l.spawn = Vector3(5, 0, 5)
	_world.add_child(WorldBuilder.build(l))
	var graph := LaneGraph.from_layout(l)
	var lane := -1
	for i in graph.lanes.size():
		if (graph.lanes[i].dir as Vector2).x > 0.5:
			lane = i
	var info: Dictionary = graph.lanes[lane]
	var bike := CarBuilder.build(CarSpecs.BIKE, 2)
	_cars.add_child(bike)
	bike.global_transform = Transform3D(Basis(Vector3.UP, atan2(-info.dir.x, -info.dir.y)), Vector3(40, WorldBuilder.PARKED_DROP + 0.6, info.points[0].y))
	TrafficDriver.attach(bike, graph, lane, 1, JunctionLocks.new())
	await _ticks(60 * 8)
	assert_gt(bike.global_position.x, 80.0, "rode on down its lane")
	assert_gt(bike.global_basis.y.y, 0.8, "upright")
	assert_eq(bike.seated(Car.LEFT).get_parent(), bike.lean, "its rider on the bike")
