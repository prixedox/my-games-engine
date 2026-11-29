extends GutTest
## A police car on its way to the player goes round a car in its lane instead of shoving it.


func test_a_police_car_goes_round_a_waiting_car_instead_of_pushing_it() -> void:
	var l := EstateLayout.new()
	l.size = Vector2(400, 60)
	l.roads.append({from = Vector2(0, 30), to = Vector2(400, 30), width = 12.0})
	l.spawn = Vector3(5, 0, 5)
	add_child_autofree(WorldBuilder.build(l))
	var graph := LaneGraph.from_layout(l)
	var lane := -1
	for i in graph.lanes.size():
		if (graph.lanes[i].dir as Vector2).x > 0.5:
			lane = i
	var z: float = graph.lanes[lane].points[0].y
	var player := Player.new()
	add_child_autofree(player)
	player.global_position = Vector3(380, 0.2, 20)
	var police := CarBuilder.build_police(1)
	add_child_autofree(police)
	police.global_transform = Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(40, WorldBuilder.PARKED_DROP, z))
	PoliceDriver.attach(police, graph, lane, player)
	# Someone in the lane ahead, handbrake on (pulled over for the siren with no room).
	var blocker := CarBuilder.build(&"hranatka", 2)
	add_child_autofree(blocker)
	blocker.global_transform = Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(60, WorldBuilder.PARKED_DROP, z))
	blocker.occupied = true
	blocker.set_controls(0.0, 0.0, 0.0, true)
	await wait_seconds(20.0)
	assert_lt(blocker.global_position.x - 60.0, 8.0, "the waiting car was not shoved down the road")
	assert_gt(police.global_position.x, blocker.global_position.x + 5.0, "the police car got past it")
