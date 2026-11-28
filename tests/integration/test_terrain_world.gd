extends GutTest
## A layout with terrain: the town stays flat on its pad, and the road, props and cars out in the
## country stand on the hills.


func _layout() -> EstateLayout:
	var l := EstateLayout.new()
	l.size = Vector2(512, 768)
	l.spawn = Vector3(60, 0, 60)
	l.roads.append({from = Vector2(100, 20), to = Vector2(100, 740), width = 8.0})
	l.props.append({kind = &"bench", pos = Vector2(130, 400), rot = 0.0, seed = 1})
	l.props.append({kind = &"bench", pos = Vector2(130, 60), rot = 0.0, seed = 2})
	var t := TerrainShape.new(3)
	t.add_ridge(PackedVector2Array([Vector2(0, 400), Vector2(512, 400)]), 30.0, 200.0)
	t.add_pad(Rect2(0, 0, 512, 120), 0.0, 60.0)
	t.grade(l.roads)
	l.terrain = t
	return l


func test_the_country_stands_on_the_terrain_and_the_town_stays_flat() -> void:
	var l := _layout()
	assert_eq(l.validate(), "")
	var world := WorldBuilder.build(l)
	add_child_autofree(world)
	await get_tree().physics_frame
	assert_null(world.get_node_or_null("Ground/Grass"), "no flat lawn under the hills")
	assert_gt(world.get_node("Terrain").get_child_count(), 0)
	var hill := l.height_at(Vector2(130, 400))
	assert_gt(hill, 10.0, "the ridge is up")
	var benches := world.get_node("Props").get_children()
	assert_almost_eq(benches[0].position.y, hill, 0.01, "the bench out on the ridge stands on it")
	assert_almost_eq(benches[1].position.y, 0.0, 0.001, "the bench in town stands at 0")
	# The road's surface follows the graded ground: a ray hits it at the road's level.
	var space := world.get_world_3d().direct_space_state
	for z: float in [60.0, 300.0, 400.0, 600.0]:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(100, 200, z), Vector3(100, -50, z), Layers.WORLD))
		assert_false(hit.is_empty(), "ground under the road at z %.0f" % z)
		assert_almost_eq(hit.position.y, l.height_at(Vector2(100, z)), 0.15, "on the road's level at z %.0f" % z)


func test_a_walker_and_a_traffic_car_start_on_the_ground() -> void:
	var l := _layout()
	var world := WorldBuilder.build(l)
	add_child_autofree(world)
	var walk := WalkGraph.from_layout(l)
	var lanes := LaneGraph.from_layout(l)
	var far := Node3D.new()
	add_child_autofree(far)
	far.global_position = Vector3(100, 0, 400)
	var pop := Population.spawn(l, walk, lanes, 2, world.get_node("Cars"), far, null, 6, 2)
	add_child_autofree(pop)
	for p in pop.pedestrians:
		var xz := Vector2(p.global_position.x, p.global_position.z)
		assert_almost_eq(p.global_position.y, walk.height_at(xz) + GroundBuilder.KERB_HEIGHT + 0.05, 0.01)
	for car in pop.traffic:
		var xz := Vector2(car.global_position.x, car.global_position.z)
		assert_almost_eq(car.global_position.y, lanes.height_at(xz) + WorldBuilder.PARKED_DROP, 0.01)
	for k in 120:
		await get_tree().physics_frame
	for car in pop.traffic:
		var xz := Vector2(car.global_position.x, car.global_position.z)
		assert_lt(absf(car.global_position.y - lanes.height_at(xz)), 1.5, "settled on the road, not through it")


func test_the_streamer_builds_terrain_in_small_steps() -> void:
	var l := _layout()
	var job := TerrainBuilder.Job.new(l.terrain, Vector2i(1, 2))
	var worst := 0.0
	var steps := 0
	while true:
		var start := Time.get_ticks_usec()
		var done := job.step()
		worst = maxf(worst, (Time.get_ticks_usec() - start) / 1000.0)
		steps += 1
		if done:
			break
	gut.p("terrain job: %d steps, worst %.1f ms" % [steps, worst])
	assert_gt(steps, 10, "spread over many steps")
	assert_lt(worst, 12.0, "no one step stalls a frame for long")
	var world := WorldBuilder.build_streamed(l)
	add_child_autofree(world)
	var streamer := WorldStreamer.new()
	add_child_autofree(streamer)
	var target := Node3D.new()
	add_child_autofree(target)
	target.global_position = Vector3(100, 0, 400)
	streamer.setup(l, world.get_node("Cells"), target)
	streamer.load_now(Vector2(100, 400))
	var cell := WorldCells.cell_of(Vector2(100, 400))
	assert_not_null(world.get_node("Cells/%s/Terrain_%d_%d" % [WorldBuilder.cell_name(cell), cell.x, cell.y]), "the cell's terrain streamed in")
