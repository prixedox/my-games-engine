extends GutTest
## In co-op the world stays loaded round every player.


func test_cells_stay_loaded_round_every_target() -> void:
	var l := EstateLayout.new()
	l.size = Vector2(2048, 256)
	l.spawn = Vector3(20, 0, 20)
	var world := WorldBuilder.build_streamed(l)
	add_child_autofree(world)
	var one := Node3D.new()
	add_child_autofree(one)
	one.global_position = Vector3(100, 0, 100)
	var two := Node3D.new()
	add_child_autofree(two)
	two.global_position = Vector3(1900, 0, 100)
	var streamer := WorldStreamer.new()
	add_child_autofree(streamer)
	streamer.setup(l, world.get_node("Cells"), one)
	streamer.add_target(two)
	# Ground detail builds a little each frame.
	for k in 600:
		await get_tree().physics_frame
		if streamer.loaded_cells().size() >= 4:
			break
	var a := WorldCells.cell_of(Vector2(100, 100))
	var b := WorldCells.cell_of(Vector2(1900, 100))
	var middle := WorldCells.cell_of(Vector2(1000, 100))
	assert_true(streamer.is_loaded(a), "round the first player")
	assert_true(streamer.is_loaded(b), "and round the second")
	assert_false(streamer.is_loaded(middle), "not the empty middle")
	streamer.remove_target(two)
	await get_tree().physics_frame
	assert_false(streamer.loaded_cells().has(b), "the second player's cells go once they leave")
	assert_true(streamer.is_loaded(a))
