extends GutTest
## A crowd's size is the game's to choose, and people far from the player cost less to animate.


func _population(count: int, player: Node3D) -> Population:
	var l := EstateLayout.new()
	l.size = Vector2(400, 60)
	l.roads.append({from = Vector2(0, 30), to = Vector2(400, 30), width = 8.0})
	l.spawn = Vector3(5, 0, 5)
	var world := WorldBuilder.build(l)
	add_child_autofree(world)
	var pop := Population.spawn(l, WalkGraph.from_layout(l), LaneGraph.new(), 3, world.get_node("Cars"), player, null, count)
	add_child_autofree(pop)
	return pop


func test_a_game_picks_how_many_walk_the_streets() -> void:
	var player := Node3D.new()
	add_child_autofree(player)
	assert_eq(_population(5, player).pedestrians.size(), 5)


func test_people_far_from_the_player_pose_less_often() -> void:
	var player := Node3D.new()
	add_child_autofree(player)
	var pop := _population(12, player)
	await wait_physics_frames(2)
	var far := 0
	for p: Pedestrian in pop.pedestrians:
		var d := p.global_position.distance_to(player.global_position)
		var every: float = p._body.pose_every_s
		if d <= Population.FULL_POSE_RANGE:
			assert_eq(every, 0.0, "posed every frame at %.0f m" % d)
		elif d > Population.HALF_POSE_RANGE:
			assert_almost_eq(every, 1.0 / 15.0, 0.001, "posed 15 times a second at %.0f m" % d)
			far += 1
	assert_gt(far, 0, "the layout puts someone far off")


func test_a_body_posed_less_often_holds_its_pose_between_and_catches_up() -> void:
	var body := BodyMesh.build(1)
	add_child_autofree(body)
	body.set_speed(1.4)
	for i in 30:
		body._process(1.0 / 60.0)
	body.pose_every_s = 0.1
	var before := body.skeleton.get_bone_pose_rotation(BodyParts.Bone.L_THIGH)
	body._process(1.0 / 60.0)
	assert_eq(body.skeleton.get_bone_pose_rotation(BodyParts.Bone.L_THIGH), before, "held between poses")
	for i in 6:
		body._process(1.0 / 60.0)
	assert_ne(body.skeleton.get_bone_pose_rotation(BodyParts.Bone.L_THIGH), before, "and posed once the time is up")


func test_far_calm_walkers_step_half_as_often_and_still_cover_the_same_ground() -> void:
	var player := Node3D.new()
	add_child_autofree(player)
	var pop := _population(12, player)
	await wait_physics_frames(2)
	var far: Array[Pedestrian] = []
	for p: Pedestrian in pop.pedestrians:
		if p.global_position.distance_to(player.global_position) > Population.FULL_STEP_RANGE:
			far.append(p)
	assert_gt(far.size(), 0, "the layout puts someone far off")
	var walker := far[0]
	assert_almost_eq(walker._step_every_s, 1.0 / 30.0, 0.001)
	# Hold the walk on a straight line so distance is comparable.
	walker.beat = PackedVector3Array([walker.global_position + Vector3(40, 0, 0), walker.global_position + Vector3(-40, 0, 0)])
	await wait_physics_frames(30)
	# Stepped by hand: an awaited physics frame here can be two.
	walker.set_physics_process(false)
	var from := walker.global_position
	var moves := 0
	var last := from
	for i in 60:
		walker._physics_process(1.0 / 60.0)
		if walker.global_position != last:
			moves += 1
		last = walker.global_position
	assert_between(moves, 25, 35, "steps on every other frame")
	var walked := Vector2(walker.global_position.x - from.x, walker.global_position.z - from.z).length()
	assert_almost_eq(walked, Pedestrian.WALK_SPEED, 0.25, "about a second's stroll in a second")
