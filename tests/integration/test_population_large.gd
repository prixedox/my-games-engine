extends GutTest
## On a map kilometres across the pool of townspeople and traffic stays round the player: it
## starts round the spawn, follows a teleport at once, and thins out where the density says so.

const LENGTH := 2600.0


func _population(player: Node3D, walkers := 20, cars := 6, density := Callable(), pick := Callable()) -> Population:
	var l := EstateLayout.new()
	l.size = Vector2(LENGTH, 60)
	# Short pieces, as between a town's junctions: each lane is a piece.
	for k in int(LENGTH / 200.0):
		l.roads.append({from = Vector2(k * 200.0, 30), to = Vector2((k + 1) * 200.0, 30), width = 8.0})
	l.spawn = Vector3(100, 0, 20)
	var world := WorldBuilder.build(l)
	add_child_autofree(world)
	var pop := Population.spawn(l, WalkGraph.from_layout(l), LaneGraph.from_layout(l), 7, world.get_node("Cars"), player, null, walkers, cars, density, pick)
	add_child_autofree(pop)
	return pop


func _player_at(xz: Vector2) -> Node3D:
	var player := Node3D.new()
	add_child_autofree(player)
	player.global_position = Vector3(xz.x, 0, xz.y)
	return player


func _flat(n: Node3D) -> Vector2:
	return Vector2(n.global_position.x, n.global_position.z)


func _about(nodes: Array) -> Array:
	return nodes.filter(func(n: Node3D) -> bool: return is_instance_valid(n) and not Population.is_parked(n))


func test_the_pool_starts_round_the_spawn() -> void:
	var pop := _population(_player_at(Vector2(100, 20)), 20, 6)
	assert_eq(pop.traffic.size(), 6, "the game picks the traffic count")
	for p in pop.pedestrians:
		assert_lte(_flat(p).distance_to(Vector2(100, 20)), Population.SETTLE_TO.y + 1.0, "walker starts near the spawn")
	# Two lane middles lie within reach (a lane per direction shares each); the rest start
	# further out and are recycled or parked by the first rounds.
	var near := pop.traffic.filter(func(c: Car) -> bool: return _flat(c).distance_to(Vector2(100, 20)) <= Population.TRAFFIC_TO.y + 1.0)
	assert_eq(near.size(), 2, "the lanes round the spawn are filled first")


func test_a_teleport_pulls_the_whole_pool_along() -> void:
	var player := _player_at(Vector2(100, 20))
	var pop := _population(player, 20, 6)
	await wait_physics_frames(3)
	var there := Vector2(2300, 30)
	player.global_position = Vector3(there.x, 0, there.y)
	pop.refill_around(there)
	for p in _about(pop.pedestrians):
		var d := _flat(p).distance_to(there)
		assert_between(d, Population.SETTLE_TO.x - 1.0, Population.SETTLE_TO.y + 1.0, "walker moved round the new spot")
	assert_eq(_about(pop.pedestrians).size(), 20, "everyone is out on the street there")
	var cars := _about(pop.traffic)
	assert_gt(cars.size(), 0, "some traffic found a free lane there")
	for car in cars:
		assert_lte(_flat(car).distance_to(there), Population.TRAFFIC_SETTLE_TO.y + 1.0, "car moved round the new spot")
	for car in pop.traffic:
		if car.parked:
			assert_false(car.visible, "a car with no room is parked out of sight")


func test_a_round_moves_no_more_than_its_cap() -> void:
	var player := _player_at(Vector2(100, 20))
	var pop := _population(player, 20, 6)
	await wait_physics_frames(3)
	var there := Vector2(1500, 30)
	player.global_position = Vector3(there.x, 0, there.y)
	assert_eq(pop.recycle_walkers(there, Population.RECYCLE_TO, Vector2.ZERO, Population.RECYCLE_WALKERS), Population.RECYCLE_WALKERS)
	assert_eq(_about(pop.pedestrians).size(), Population.RECYCLE_WALKERS, "the rest wait parked for the next round")
	# A few rounds of the running game fill the street.
	await wait_seconds(Population.RECYCLE_EVERY_S * 6.0)
	assert_eq(_about(pop.pedestrians).size(), 20)


func test_a_quiet_place_keeps_most_of_the_pool_parked() -> void:
	# Busy in the first kilometre, near-empty beyond.
	var density := func(xz: Vector2) -> float: return 1.0 if xz.x < 1000.0 else 0.2
	var player := _player_at(Vector2(100, 20))
	var pop := _population(player, 20, 6, density)
	await wait_physics_frames(3)
	var there := Vector2(2000, 30)
	# Cars that started out there already stay; only the rest are held to the density.
	var already := pop.traffic.filter(func(c: Car) -> bool: return _flat(c).distance_to(there) <= Population.TRAFFIC_FAR).size()
	player.global_position = Vector3(there.x, 0, there.y)
	pop.refill_around(there)
	assert_eq(_about(pop.pedestrians).size(), 4, "a fifth of the pool out where the density is 0.2")
	for p in pop.pedestrians:
		if Population.is_parked(p):
			assert_false(p.visible, "the rest are parked out of sight")
	assert_lte(_about(pop.traffic).size(), maxi(1, already), "and about a fifth of the traffic")
	# Back in town everyone comes out again.
	player.global_position = Vector3(300, 0, 30)
	pop.refill_around(Vector2(300, 30))
	assert_eq(_about(pop.pedestrians).size(), 20)


func test_spots_where_the_density_is_nil_are_never_picked() -> void:
	var density := func(xz: Vector2) -> float: return 0.0 if xz.x > 2350.0 else 1.0
	var player := _player_at(Vector2(100, 20))
	var pop := _population(player, 20, 6, density)
	await wait_physics_frames(3)
	var there := Vector2(2300, 30)
	player.global_position = Vector3(there.x, 0, there.y)
	pop.refill_around(there)
	for p in _about(pop.pedestrians):
		assert_lte(p.global_position.x, 2350.0, "nobody placed on the empty side")


func test_a_parked_car_leaves_its_junction_free() -> void:
	var player := _player_at(Vector2(100, 20))
	var pop := _population(player, 4, 6)
	await wait_physics_frames(3)
	var car: Car = pop.traffic[0]
	var driver: TrafficDriver = car.get_node("TrafficDriver")
	driver.holding = 0
	pop.junction_locks.claim(0, driver)
	car.global_position = Vector3(2500, 1, 30)
	pop.recycle_cars(Vector2(100, 20), Population.TRAFFIC_TO, Vector2.ZERO, 0)
	assert_true(car.parked, "a far car beyond this round's cap is parked")
	assert_eq(driver.holding, -1)
	assert_true(pop.junction_locks.claim(0, self), "its junction is free for others")


func test_a_game_picks_the_traffic_models_but_the_patrol_stays_police() -> void:
	var spec := CarSpecs.get_spec(&"hranatka")
	spec.name = "Test Hatch"
	assert_true(CarSpecs.register(&"test_traffic_hatch", spec))
	var pick := func(_rng: RandomNumberGenerator) -> StringName: return &"test_traffic_hatch"
	var pop := _population(_player_at(Vector2(100, 20)), 2, 8, Callable(), pick)
	for i in pop.traffic.size():
		if i == Population.PATROL:
			assert_true(pop.traffic[i].get_node("TrafficDriver") != null and pop.traffic[i].lights.size() > 0, "the patrol is a police car")
		else:
			assert_eq(pop.traffic[i].kind, &"test_traffic_hatch")


func test_no_two_walkers_are_put_in_one_spot() -> void:
	var player := _player_at(Vector2(100, 20))
	var pop := _population(player, 60, 2)
	await wait_physics_frames(3)
	var there := Vector2(1500, 30)
	player.global_position = Vector3(there.x, 0, there.y)
	pop.refill_around(there)
	var about := _about(pop.pedestrians)
	for i in about.size():
		for j in range(i + 1, about.size()):
			assert_gte(_flat(about[i]).distance_to(_flat(about[j])), Population.SPOT_CLEAR, "%s and %s apart" % [about[i].name, about[j].name])
	for k in 60:
		await get_tree().physics_frame
	for p in about:
		assert_lt(p.velocity.length(), 10.0, "%s walks, not flung" % p.name)
