extends GutTest
## A terrain cell's collider matches the shape it was built from.


func test_the_collider_matches_height_at() -> void:
	var t := TerrainShape.new(9)
	t.add_ridge(PackedVector2Array([Vector2(0, 300), Vector2(600, 300)]), 40.0, 200.0)
	t.grade([] as Array[Dictionary])
	var cell := Vector2i(1, 1)
	var chunk := TerrainBuilder.chunk(t, cell)
	add_child_autofree(chunk)
	await get_tree().physics_frame
	var space := chunk.get_world_3d().direct_space_state
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var worst := 0.0
	for k in 40:
		var xz := Vector2(256, 256) + Vector2(rng.randf_range(1, 255), rng.randf_range(1, 255))
		var q := PhysicsRayQueryParameters3D.create(Vector3(xz.x, 200, xz.y), Vector3(xz.x, -100, xz.y), Layers.WORLD)
		var hit := space.intersect_ray(q)
		assert_false(hit.is_empty(), "ground under %s" % xz)
		if not hit.is_empty():
			worst = maxf(worst, absf(hit.position.y - t.height_at(xz)))
	assert_lt(worst, 0.1, "collider within 0.1 m of height_at, worst %.3f" % worst)
	var near: MeshInstance3D = chunk.get_node("Near")
	var far: MeshInstance3D = chunk.get_node("Far")
	assert_eq(near.visibility_range_end, TerrainBuilder.LOD_RANGE)
	assert_eq(far.visibility_range_begin, TerrainBuilder.LOD_RANGE)
	assert_lt(far.mesh.get_faces().size(), near.mesh.get_faces().size() / 8, "the far mesh is coarse")
