extends GutTest
## Forests, hedges and fields in a streamed world on terrain: they stream in with their cell,
## stand on the hills and stop a car.


func _layout() -> EstateLayout:
	var l := EstateLayout.new()
	l.size = Vector2(512, 512)
	l.spawn = Vector3(20, 0, 20)
	l.roads.append({from = Vector2(250, 10), to = Vector2(250, 500), width = 7.0, verge = &"grass"})
	l.forests.append({rect = Rect2(270, 20, 230, 230), density = 1.0, seed = 3})
	l.fields.append({rect = Rect2(20, 260, 200, 200), crop = &"wheat"})
	l.hedges.append({points = PackedVector2Array([Vector2(20, 256), Vector2(220, 256)]), kind = &"hedge"})
	l.hedges.append({points = PackedVector2Array([Vector2(258, 260), Vector2(258, 500)]), kind = &"poplars"})
	var t := TerrainShape.new(8)
	t.add_ridge(PackedVector2Array([Vector2(0, 150), Vector2(512, 150)]), 20.0, 200.0)
	t.grade(l.roads)
	l.terrain = t
	return l


func test_the_wood_streams_in_with_its_cell_and_its_trunks_stop_a_car() -> void:
	var l := _layout()
	assert_eq(l.validate(), "")
	var world := WorldBuilder.build_streamed(l)
	add_child_autofree(world)
	var streamer := WorldStreamer.new()
	add_child_autofree(streamer)
	var target := Node3D.new()
	add_child_autofree(target)
	target.global_position = Vector3(380, 0, 130)
	streamer.setup(l, world.get_node("Cells"), target)
	streamer.load_now(Vector2(380, 130))
	var cell := world.get_node("Cells/%s" % WorldBuilder.cell_name(Vector2i(1, 0)))
	var chunks := cell.find_children("Countryside_*", "Node3D", false, false)
	assert_eq(chunks.size(), 16, "every chunk of the wooded cell")
	await get_tree().physics_frame
	await get_tree().physics_frame
	# A car-height ray along a line of trees meets a trunk before it leaves the wood.
	var tree: Transform3D = Countryside.placements(l, Vector2i(5, 1))[&"spruce"][0]
	var from := tree.origin + Vector3(-8, 1.0, 0)
	var space := world.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, tree.origin + Vector3(1, 1.0, 0), Layers.WORLD))
	assert_false(hit.is_empty(), "a trunk is in the way")
	if not hit.is_empty():
		assert_lt(hit.position.distance_to(tree.origin + Vector3(0, 1.0, 0)), 8.5)


func test_one_chunk_builds_inside_a_frame() -> void:
	var l := _layout()
	# The streamer builds a cell's terrain first, and the shared meshes are made once per run.
	TerrainBuilder.chunk(l.terrain, Vector2i(1, 0)).free()
	Countryside.prepare()
	var worst := 0.0
	for chunk in Countryside.chunks_in(l, Vector2i(1, 0)):
		var start := Time.get_ticks_usec()
		var node := Countryside.build(l, chunk)
		worst = maxf(worst, (Time.get_ticks_usec() - start) / 1000.0)
		node.free()
	gut.p("countryside chunk: worst %.1f ms" % worst)
	assert_lt(worst, 12.0, "a streamed chunk never stalls a frame for long")


func test_the_whole_world_build_has_countryside_and_coloured_fields() -> void:
	var l := _layout()
	var world := WorldBuilder.build(l)
	add_child_autofree(world)
	assert_gt(world.get_node("Countryside").get_child_count(), 16)
	var terrain := world.get_node("Terrain/Terrain_0_1/Near") as MeshInstance3D
	var colours: PackedColorArray = terrain.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var wheat := 0
	for c in colours:
		if c.a < 0.01:
			wheat += 1
	assert_eq(wheat, 50 * 50, "the wheat field's posts")
