extends GutTest
## Forests, hedgerows and fields: where they grow, how they meet across chunks, what they cost.


func _layout() -> EstateLayout:
	var l := EstateLayout.new()
	l.size = Vector2(512, 512)
	l.spawn = Vector3(20, 0, 20)
	l.roads.append({from = Vector2(300, 10), to = Vector2(300, 500), width = 8.0, verge = &"grass"})
	l.forests.append({rect = Rect2(40, 40, 400, 200), density = 1.0, seed = 5})
	l.hedges.append({points = PackedVector2Array([Vector2(200, 300), Vector2(400, 300), Vector2(400, 480)]), kind = &"hedge"})
	l.hedges.append({points = PackedVector2Array([Vector2(310, 260), Vector2(310, 500)]), kind = &"poplars"})
	return l


func _all(l: EstateLayout, kind: StringName) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for cell: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
		for chunk in Countryside.chunks_in(l, cell):
			out.append_array(Countryside.placements(l, chunk)[kind])
	return out


func test_validate_catches_countryside_mistakes() -> void:
	var l := _layout()
	assert_eq(l.validate(), "")
	l.forests[0].density = 9.0
	assert_string_contains(l.validate(), "forest 0 has density")
	l = _layout()
	l.forests[0].rect = Rect2(400, 400, 200, 50)
	assert_string_contains(l.validate(), "forest 0")
	l = _layout()
	l.hedges[0].kind = &"wall"
	assert_string_contains(l.validate(), "unknown kind 'wall'")
	l = _layout()
	l.hedges[1].points = PackedVector2Array([Vector2(1, 1)])
	assert_string_contains(l.validate(), "at least 2")
	l = _layout()
	l.fields.append({rect = Rect2(10, 300, 100, 100), crop = &"wheat"})
	assert_string_contains(l.validate(), "no terrain")
	l.terrain = TerrainShape.new(1)
	l.terrain.grade(l.roads)
	assert_eq(l.validate(), "")
	l.fields[0].crop = &"maize"
	assert_string_contains(l.validate(), "unknown crop 'maize'")


func test_a_forest_fills_its_rect_at_its_density_and_leaves_the_road_clear() -> void:
	var l := _layout()
	var trees := _all(l, &"broadleaf") + _all(l, &"spruce")
	# 400 x 200 m at one tree per 100 m², less the road's strip through it.
	var road_share := 16.0 / 400.0
	assert_almost_eq(float(trees.size()), 800.0 * (1.0 - road_share), 60.0, "about one tree per 100 m²")
	assert_gt(_all(l, &"broadleaf").size(), 100, "the mix has broadleaf trees")
	assert_gt(_all(l, &"spruce").size(), 100, "and spruces")
	var seen := {}
	for t in trees:
		var xz := Vector2(t.origin.x, t.origin.z)
		assert_true(l.forests[0].rect.has_point(xz), "%s is in the forest" % xz)
		assert_true(absf(xz.x - 300.0) > 4.0 + Countryside.TREE_CLEARANCE, "%s is off the road" % xz)
		assert_almost_eq(t.origin.y, l.height_at(xz) - Countryside.SINK, 0.001)
		assert_false(seen.has(xz), "no tree twice where chunks meet")
		seen[xz] = true
	var nearest := INF
	for i in 200:
		for j in range(i + 1, 200):
			nearest = minf(nearest, trees[i].origin.distance_to(trees[j].origin))
	assert_gt(nearest, 1.5, "the jittered grid keeps trunks apart")


func test_the_same_layout_grows_the_same_trees() -> void:
	var a := _all(_layout(), &"spruce")
	var b := _all(_layout(), &"spruce")
	assert_eq(a, b)


func test_hedges_follow_their_line_and_open_where_it_crosses_a_road() -> void:
	var l := _layout()
	var pieces := _all(l, &"hedge")
	# 200 m + 180 m of line at 1.8 m a piece, less the gap over the 8 m road and its clearance.
	assert_almost_eq(float(pieces.size()), 380.0 / Countryside.HEDGE_PIECE - 6.0, 3.0)
	for t in pieces:
		var xz := Vector2(t.origin.x, t.origin.z)
		assert_true(absf(xz.x - 300.0) > 4.0, "no hedge on the road at %s" % xz)
		var on_line := is_equal_approx(xz.y, 300.0) or is_equal_approx(xz.x, 400.0)
		assert_true(on_line, "%s lies on the hedge's line" % xz)
		var along := t.basis.x.normalized()
		var expected := Vector3.RIGHT if is_equal_approx(xz.y, 300.0) else Vector3.BACK
		assert_almost_eq(absf(along.dot(expected)), 1.0, 0.001, "the piece lies along its segment")
	var poplars := _all(l, &"poplar")
	assert_eq(poplars.size(), floori(240.0 / Countryside.POPLAR_GAP))


func test_a_forest_chunk_builds_near_and_far_trees_with_a_trunk_each() -> void:
	var l := _layout()
	var chunk := Vector2i(1, 1)
	var node := Countryside.build(l, chunk)
	add_child_autofree(node)
	var placed := Countryside.placements(l, chunk)
	var near: MultiMeshInstance3D = node.get_node("BroadleafNear")
	var far: MultiMeshInstance3D = node.get_node("BroadleafFar")
	assert_eq(near.multimesh.instance_count, placed[&"broadleaf"].size())
	assert_eq(near.visibility_range_end, Countryside.NEAR_RANGE)
	assert_eq(far.visibility_range_begin, Countryside.NEAR_RANGE)
	assert_eq(far.visibility_range_end, Countryside.FAR_RANGE)
	assert_eq(far.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var trees: int = placed[&"broadleaf"].size() + placed[&"spruce"].size()
	var trunks := node.get_node("Trunks")
	assert_eq(trunks.get_child_count(), trees, "a collider per trunk")
	var first: CollisionShape3D = trunks.get_child(0)
	var foot := node.position + first.position - Vector3(0, (first.shape as CylinderShape3D).height / 2.0, 0)
	assert_almost_eq(foot, placed[&"broadleaf"][0].origin, Vector3.ONE * 0.001, "the first broadleaf's trunk stands where it was placed")
	assert_lt(far.multimesh.mesh.get_faces().size() / 3, 80, "the stand-in is a few dozen triangles")


func test_a_cell_of_forest_and_hedges_stays_inside_the_countryside_budget() -> void:
	var l := _layout()
	# A whole cell of wood at one tree per 100 m², with the hedge and poplars running through it.
	l.forests[0].rect = Rect2(256, 0, 256, 256)
	var surfaces := 0
	var triangles := 0
	for chunk in Countryside.chunks_in(l, Vector2i(1, 0)):
		var node := Countryside.build(l, chunk)
		for mmi: MultiMeshInstance3D in node.find_children("*", "MultiMeshInstance3D", false, false):
			surfaces += mmi.multimesh.mesh.get_surface_count()
			triangles += mmi.multimesh.mesh.get_faces().size() / 3 * mmi.multimesh.instance_count
		node.free()
	gut.p("forest cell: %d surfaces, %d triangles" % [surfaces, triangles])
	assert_lte(surfaces, 120, "Hradov's countryside cell budget")
	assert_lte(triangles, 64000, "Hradov's cell triangle budget, counting near and far instances")


func test_stand_ins_face_outwards() -> void:
	for kind: StringName in [&"broadleaf", &"spruce", &"poplar"]:
		var arrays := Countryside.far_mesh(kind).surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var outward := 0
		for i in verts.size():
			if normals[i].dot(Vector3(verts[i].x, 0, verts[i].z)) >= 0.0:
				outward += 1
		assert_gt(outward, verts.size() * 9 / 10, "%s's normals point out of it" % kind)


func test_fields_colour_the_terrain_under_them() -> void:
	var t := TerrainShape.new(2)
	t.grade([] as Array[Dictionary])
	var fields: Array[Dictionary] = [
		{rect = Rect2(300, 20, 100, 100), crop = &"rapeseed"},
		{rect = Rect2(20, 20, 100, 100), crop = &"ploughed"},
	]
	var chunk := TerrainBuilder.chunk(t, Vector2i(1, 0), fields)
	var near: MeshInstance3D = chunk.get_node("Near")
	var arrays := near.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var rapeseed := 0
	for i in verts.size():
		var world := Vector2(verts[i].x + 256.0, verts[i].z)
		var c := colours[i]
		if fields[0].rect.has_point(world):
			rapeseed += 1
			assert_true(c.is_equal_approx(TerrainBuilder.CROP_COLOURS[&"rapeseed"]) or (c - TerrainBuilder.CROP_COLOURS[&"rapeseed"]).get_luminance() < 0.01, "rapeseed colour at %s, got %s" % [world, c])
		else:
			assert_eq(c.a, 1.0, "grass outside the field at %s" % world)
	assert_eq(rapeseed, 25 * 25, "every post of the 100 m field")
	chunk.free()
