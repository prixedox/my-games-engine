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
	var beyond := 0
	for p: Pedestrian in pop.pedestrians:
		var d := p.global_position.distance_to(player.global_position)
		var every: float = p._body.pose_every_s
		if d <= Population.FULL_POSE_RANGE:
			assert_eq(every, 0.0, "posed every frame at %.0f m" % d)
		elif d > Population.NO_POSE_FROM and p.is_light():
			assert_eq(every, INF, "a glider this far off is not posed at %.0f m" % d)
			beyond += 1
		elif d > Population.HALF_POSE_RANGE:
			assert_almost_eq(every, 1.0 / 15.0, 0.001, "posed 15 times a second at %.0f m" % d)
			far += 1
	assert_gt(far, 0, "the layout puts someone far off")
	assert_gt(beyond, 0, "and someone beyond posing")


func test_people_out_of_view_pose_less_often() -> void:
	var player := Node3D.new()
	add_child_autofree(player)
	var pop := _population(12, player)
	var camera := Camera3D.new()
	add_child_autofree(camera)
	camera.current = true
	# High above, looking straight up: nobody is in view.
	camera.global_position = Vector3(5, 50, 5)
	camera.look_at(Vector3(5, 100, 5), Vector3.FORWARD)
	await wait_seconds(Population.DETAIL_EVERY_S + 0.1)
	for p: Pedestrian in pop.pedestrians:
		var unposed := p.is_light() and p.global_position.distance_to(player.global_position) > Population.NO_POSE_FROM
		assert_almost_eq(p._body.pose_every_s, INF if unposed else Population.OUT_OF_VIEW_POSE_S, 0.001)
	# The player beside someone, the camera looking straight down on them.
	var here := pop.pedestrians[0].global_position
	player.global_position = here
	camera.global_position = here + Vector3.UP * 40
	camera.look_at(here, Vector3.FORWARD)
	await wait_seconds(Population.DETAIL_EVERY_S + 0.1)
	var near_seen := 0
	for p: Pedestrian in pop.pedestrians:
		if p.global_position.distance_to(player.global_position) <= Population.FULL_POSE_RANGE and camera.is_position_in_frustum(p.global_position + Vector3.UP):
			assert_eq(p._body.pose_every_s, 0.0, "in view and near: every frame")
			near_seen += 1
	assert_gt(near_seen, 0, "someone near is in view")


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
