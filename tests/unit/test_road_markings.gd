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
