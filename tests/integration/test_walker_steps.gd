extends GutTest
## A townsperson walks up a kerb and a taller step in their way.


func _walk_onto(step_height: float) -> Pedestrian:
	var world := Node3D.new()
	add_child_autofree(world)
	var ground := StaticBody3D.new()
	for spec: Array in [[Vector3(0, -0.5, 0), Vector3(40, 1, 40)], [Vector3(0, step_height / 2.0, -6), Vector3(40, step_height, 8)]]:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = spec[1]
		shape.shape = box
		shape.position = spec[0]
		ground.add_child(shape)
	world.add_child(ground)
	var graph := WalkGraph.new()
	graph.points = PackedVector2Array([Vector2(0, 2), Vector2(0, -6)])
	graph.neighbours = [PackedInt32Array([1]), PackedInt32Array([0])]
	var ped := Pedestrian.spawn(graph, 0, 7)
	ped.beat = PackedVector3Array([Vector3(0, 0, -6)])
	world.add_child(ped)
	ped.global_position = Vector3(0, 0.05, 2)
	for i in 360:
		await wait_physics_frames(1)
		if ped.global_position.z < -4.0:
			break
	return ped


func test_walks_up_a_kerb() -> void:
	var ped := await _walk_onto(GroundBuilder.KERB_HEIGHT)
	assert_lt(ped.global_position.z, -4.0, "got onto the pavement")
	assert_gt(ped.global_position.y, GroundBuilder.KERB_HEIGHT - 0.05)


func test_walks_up_a_step_taller_than_the_capsule_rides() -> void:
	var ped := await _walk_onto(0.2)
	assert_lt(ped.global_position.z, -4.0, "got up the step")
	assert_gt(ped.global_position.y, 0.15)
