extends GutTest


func _layout(surface: StringName) -> EstateLayout:
	var l := EstateLayout.new()
	l.size = Vector2(200, 200)
	l.roads.append({from = Vector2(0, 100), to = Vector2(200, 100), width = 10.0, surface = surface})
	l.roads.append({from = Vector2(100, 0), to = Vector2(100, 200), width = 10.0, surface = surface})
	l.spawn = Vector3(5, 0, 5)
	return l


func _quads(root: Node3D) -> int:
	var tris := 0
	for mi: MeshInstance3D in root.get_children():
		tris += mi.mesh.surface_get_array_len(0) / 3
	return tris / 2


func test_asphalt_roads_are_painted_and_faces_look_up() -> void:
	var root := RoadMarkings.build(_layout(&"asphalt"))
	assert_gt(_quads(root), 40, "dashes, edge lines, stop lines and zebras")
	var mi: MeshInstance3D = root.get_child(0)
	var verts: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	# Godot's front face winds clockwise seen from the front, here from above.
	var n := (verts[1] - verts[0]).cross(verts[2] - verts[0])
	assert_lt(n.y, 0.0, "clockwise from above, so the paint is not culled")
	for v in verts:
		assert_almost_eq(v.y, GroundBuilder.ROAD_TOP + RoadMarkings.LIFT, 0.001)
	root.free()


func test_other_surfaces_stay_bare() -> void:
	var root := RoadMarkings.build(_layout(&"cobble"))
	assert_eq(root.get_child_count(), 0)
	root.free()


func test_road_wear_scatters_on_asphalt_only_and_repeats_for_a_seed() -> void:
	var l := _layout(&"asphalt")
	l.roads.append({from = Vector2(0, 20), to = Vector2(200, 20), width = 8.0, surface = &"cobble"})
	LayoutKit.scatter_road_wear(l, 3, 10.0)
	assert_eq(l.decals.size(), 40, "10 per 100 m over two 200 m asphalt roads")
	for d: Dictionary in l.decals:
		assert_true(d.kind in EstateLayout.DECAL_KINDS)
		var on_cobbles: bool = absf(d.pos.y - 20.0) < 4.0 and absf(d.pos.x - 100.0) > 5.0
		assert_false(on_cobbles, "none on the cobbled road at z 20 (away from the asphalt one crossing it)")
	var again := _layout(&"asphalt")
	LayoutKit.scatter_road_wear(again, 3, 10.0)
	assert_eq(again.decals[0].pos, l.decals[0].pos)


func test_yards_get_a_tag_or_two_off_the_street_front() -> void:
	var spec := {kind = &"workshop", rect = Rect2(0, 0, 9, 8), front = Vector2.DOWN, seed = 4}
	var tags := ModernBuilder.yard_graffiti(spec, Vector2(9, 8))
	assert_between(tags.size(), 1, 2)
	for t: Dictionary in tags:
		assert_ne(t.normal, Vector3.BACK, "the street front (+Z) stays clean")
