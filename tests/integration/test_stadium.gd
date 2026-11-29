extends GutTest
## The football ground: its pitch fits inside the stands, people walk in through the gate onto
## the pitch and up the terraces, and the whole ground stays within a cell's frame budget.

const RECT := Rect2(80, 120, 140, 100)


func _layout(front: Vector2) -> EstateLayout:
	var l := EstateLayout.new()
	l.size = Vector2(300, 300)
	l.spawn = Vector3(20, 0, 20)
	l.roads.append({from = Vector2(10, 230), to = Vector2(290, 230), width = 8.0})
	l.buildings.append({kind = &"stadium", rect = RECT, front = front, seed = 1})
	return l


func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD))


func test_the_pitch_fits_inside_the_stands_at_full_size_when_there_is_room() -> void:
	var plan := StadiumBuilder.plan_of(RECT.size)
	assert_eq(plan.pitch.size, StadiumBuilder.MAX_PITCH)
	var small := StadiumBuilder.plan_of(StadiumBuilder.MIN_SIZE)
	assert_gt(small.pitch.size.x, 90.0, "the smallest ground still has a pitch of about 90 m")
	for t: Dictionary in small.terraces:
		assert_false(t.rect.intersects(small.pitch.grow(StadiumBuilder.PITCH_MARGIN)), "no terrace runs onto the pitch")
	assert_false(small.stand.rect.intersects(small.pitch.grow(StadiumBuilder.PITCH_MARGIN)))


func test_validate_names_a_ground_too_small_or_without_a_front() -> void:
	var l := _layout(Vector2(0, 1))
	assert_eq(l.validate(), "")
	l.buildings[0].rect = Rect2(80, 120, 100, 100)
	assert_string_contains(l.validate(), "expected at least")
	l.buildings[0].rect = RECT
	l.buildings[0].erase("front")
	assert_string_contains(l.validate(), "needs `front`")


func test_people_walk_in_through_the_gate_onto_the_pitch_and_up_the_terraces() -> void:
	var l := _layout(Vector2(0, 1))
	var world := WorldBuilder.build(l)
	add_child_autofree(world)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := world.get_world_3d().direct_space_state
	var plan := StadiumBuilder.plan_of(RECT.size)
	var centre := RECT.get_center()
	var spot := Vector3(centre.x + plan.pitch.get_center().x, 1.0, centre.y + plan.pitch.get_center().y)
	assert_true(_ray(space, Vector3(centre.x, 1.0, RECT.end.y + 3.0), spot).is_empty(), "nothing stands between the street and the centre spot at waist height")
	assert_false(_ray(space, Vector3(centre.x + 20.0, 1.0, RECT.end.y + 3.0), Vector3(centre.x + 20.0, 1.0, centre.y)).is_empty(), "the wall closes the ground beside the gate")
	# Mid-tread halfway up the east terrace, the slope meets the step.
	var t: Dictionary = plan.terraces[1]
	var step: Vector2 = t.step
	var mid := Vector2(t.rect.get_center().x + step.x / 2.0, 0.0) + Vector2(centre.x, centre.y + 10.0)
	var hit := _ray(space, Vector3(mid.x, 20.0, mid.y), Vector3(mid.x, -1.0, mid.y))
	assert_false(hit.is_empty())
	var under: float = (floorf((t.rect.size.x / 2.0 + step.x / 2.0) / step.x) + 1.0) * step.y
	assert_almost_eq(hit.position.y, under, step.y / 2.0 + 0.01, "feet meet the terrace step")


func test_a_turned_ground_keeps_its_gate_on_the_street_side() -> void:
	var l := EstateLayout.new()
	l.size = Vector2(300, 300)
	l.spawn = Vector3(20, 0, 20)
	var rect := Rect2(100, 80, 100, 140)
	l.buildings.append({kind = &"stadium", rect = rect, front = Vector2(1, 0), seed = 2})
	assert_eq(l.validate(), "")
	var world := WorldBuilder.build(l)
	add_child_autofree(world)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := world.get_world_3d().direct_space_state
	var c := rect.get_center()
	assert_true(_ray(space, Vector3(rect.end.x + 3.0, 1.0, c.y), Vector3(c.x + 20.0, 1.0, c.y)).is_empty(), "the gate opens east")
	assert_false(_ray(space, Vector3(rect.position.x - 3.0, 1.0, c.y), Vector3(c.x, 1.0, c.y)).is_empty(), "the back wall closes the west side")


func test_the_ground_stays_within_a_cells_frame_budget() -> void:
	var spec := {kind = &"stadium", rect = RECT, front = Vector2(0, 1), seed = 3}
	var mesh := StadiumBuilder.mesh_for(spec)
	var triangles := 0
	for s in mesh.get_surface_count():
		triangles += mesh.surface_get_array_index_len(s) / 3 if mesh.surface_get_array_index_len(s) > 0 else mesh.surface_get_array_len(s) / 3
	assert_lt(mesh.get_surface_count(), 12, "a handful of materials")
	assert_lt(triangles, 20000, "well inside 64 k triangles a cell")
	gut.p("stadium: %d surfaces, %d triangles" % [mesh.get_surface_count(), triangles])
