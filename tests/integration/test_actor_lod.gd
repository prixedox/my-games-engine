extends GutTest
## Townspeople and traffic far from the player drop the physics and glide along their graphs,
## and take it up again as the player comes near or something reaches them.

const LINES: Array[float] = [50.0, 200.0, 350.0, 500.0]


func _town(player: Node3D, walkers := 80, cars := 30) -> Population:
	var l := EstateLayout.new()
	l.size = Vector2(560, 560)
	for v in LINES:
		l.roads.append({from = Vector2(0, v), to = Vector2(560, v), width = 10.0})
		l.roads.append({from = Vector2(v, 0), to = Vector2(v, 560), width = 10.0})
	l.spawn = Vector3(270, 0, 270)
	var world := WorldBuilder.build(l)
	add_child_autofree(world)
	var pop := Population.spawn(l, WalkGraph.from_layout(l), LaneGraph.from_layout(l), 11, world.get_node("Cars"), player, null, walkers, cars)
	add_child_autofree(pop)
	return pop


func _player_at(at: Vector3) -> Node3D:
	var player := Node3D.new()
	add_child_autofree(player)
	player.global_position = at
	return player


func _all_finite(pop: Population) -> bool:
	for p in pop.pedestrians:
		if is_instance_valid(p) and not p.global_position.is_finite():
			return false
	for car in pop.traffic:
		if is_instance_valid(car) and not car.global_position.is_finite():
			return false
	return true


func test_most_of_a_big_pool_goes_light_and_comes_back_cleanly() -> void:
	var player := _player_at(Vector3(270, 0, 270))
	var pop := _town(player)
	await wait_seconds(5.0)
	var modes := pop.actor_modes()
	gut.p("after 5 s: %s" % modes)
	var light: int = modes.walkers_light + modes.cars_light
	var all: int = light + modes.walkers_full + modes.cars_full
	assert_gt(modes.cars_light, 0, "some traffic glides")
	assert_gte(float(light) / all, 0.6, "most of the pool is light")
	assert_true(_all_finite(pop), "nobody NaN")
	for p in pop.pedestrians:
		var d := p.global_position.distance_to(player.global_position)
		if p.is_light():
			assert_gt(d, Population.WALKER_FULL_WITHIN, "a light walker is far from the player")
	# Gliders walk their edges: the light ones moved over the last seconds.
	var before := {}
	for p in pop.pedestrians:
		before[p] = p.global_position
	await wait_seconds(2.0)
	var moved := 0
	for p in pop.pedestrians:
		if p.is_light() and before.has(p) and p.global_position.distance_to(before[p]) > 1.0:
			moved += 1
	assert_gt(moved, 10, "light walkers walk on")
	# The player crosses town: those near come back to full physics, nobody on top of anyone.
	player.global_position = Vector3(60, 0, 60)
	await wait_seconds(1.0)
	for p in pop.pedestrians:
		if is_instance_valid(p) and not Population.is_parked(p) and p.global_position.distance_to(player.global_position) < Population.WALKER_FORCE_FULL:
			assert_false(p.is_light(), "full again near the player")
	var people := pop.pedestrians.filter(func(p: Pedestrian) -> bool: return is_instance_valid(p) and not Population.is_parked(p) and not p.is_light())
	for i in people.size():
		for j in range(i + 1, people.size()):
			var gap := Vector2(people[i].global_position.x - people[j].global_position.x, people[i].global_position.z - people[j].global_position.z).length()
			assert_gt(gap, 0.2, "two people full and on top of each other")
	await wait_seconds(1.0)
	assert_true(_all_finite(pop), "nobody NaN after switching back")


func test_a_light_car_drives_its_lane_and_leaves_at_its_speed() -> void:
	var player := _player_at(Vector3(270, 0, 270))
	var pop := _town(player, 0, 12)
	await wait_seconds(4.0)
	var light: Array = pop.traffic.filter(func(c: Car) -> bool: return not c.parked and c.get_node("TrafficDriver").is_light())
	assert_gt(light.size(), 0)
	var car: Car = light[0]
	var driver: TrafficDriver = car.get_node("TrafficDriver")
	var from := car.global_position
	await wait_seconds(2.0)
	assert_true(driver.is_light())
	assert_gt(car.global_position.distance_to(from), 5.0, "a light car keeps driving")
	var lane: Dictionary = driver.brain.graph.lanes[driver.brain.lane]
	var xz := Vector2(car.global_position.x, car.global_position.z)
	var line := Geometry2D.get_closest_point_to_segment(xz, lane.points[0], lane.points[lane.points.size() - 1])
	assert_lt(xz.distance_to(line), 3.0, "on its lane")
	assert_almost_eq(car.global_basis.y.dot(Vector3.UP), 1.0, 0.001, "upright")
	var speed: float = driver._light_speed
	driver.go_full()
	assert_false(car.freeze, "back to the physics")
	assert_almost_eq(car.linear_velocity.length(), speed, 0.01, "at the speed it glided")
	player.global_position = car.global_position
	await wait_seconds(1.0)
	assert_false(driver.is_light(), "stays full near the player")
	assert_true(car.global_position.is_finite())


func test_a_moving_car_from_outside_the_pool_brings_people_back_first() -> void:
	var player := _player_at(Vector3(270, 0, 270))
	var pop := _town(player, 40, 0)
	await wait_seconds(1.0)
	var glider: Pedestrian
	for p in pop.pedestrians:
		if p.is_light():
			glider = p
			break
	assert_not_null(glider)
	var car := CarBuilder.build(&"lidovka", 1)
	add_child_autofree(car)
	car.global_position = glider.global_position + Vector3(5, 0.5, 0)
	car.launch(Vector3(0, 0, 3))
	await wait_seconds(Population.DETAIL_EVERY_S * 2.0)
	assert_false(glider.is_light(), "a car within reach: full physics again")


func test_a_hurt_glider_takes_the_physics_back() -> void:
	var player := _player_at(Vector3(270, 0, 270))
	var pop := _town(player, 40, 0)
	await wait_seconds(1.0)
	var glider: Pedestrian
	for p in pop.pedestrians:
		if p.is_light():
			glider = p
			break
	assert_not_null(glider)
	glider.take_damage(5.0, null)
	assert_false(glider.is_light())


func test_a_light_car_taken_over_or_carjacked_is_the_physics_again() -> void:
	var player := _player_at(Vector3(270, 0, 270))
	var pop := _town(player, 0, 12)
	await wait_seconds(2.0)
	var light: Array = pop.traffic.filter(func(c: Car) -> bool: return not c.parked and c.get_node("TrafficDriver").is_light())
	assert_gt(light.size(), 1)
	var taken: Car = light[0]
	var driver: TrafficDriver = taken.get_node("TrafficDriver")
	assert_almost_eq(taken.linear_velocity.length(), driver._light_speed, 0.01, "a light car tells its real speed")
	# A game stops the driver to steer the car itself.
	driver.set_physics_process(false)
	await wait_seconds(Population.DETAIL_EVERY_S * 2.0)
	assert_false(driver.is_light())
	assert_false(taken.freeze)
	# A carjack removes the driver of a light car.
	var jacked: Car = light[1]
	jacked.get_node("TrafficDriver").free()
	assert_false(jacked.freeze, "no driver left to unfreeze it later")
