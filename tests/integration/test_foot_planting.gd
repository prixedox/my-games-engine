extends GutTest
## Feet on uneven ground: each sole on what is under it.

const SLOPE_DEG := 30.0


func before_each() -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(10, 1, 10)
	shape.position.y = -0.5
	ground.add_child(shape)
	ground.rotation.z = deg_to_rad(SLOPE_DEG)
	ground.collision_layer = Layers.WORLD
	add_child_autofree(ground)


## How far each foot's lower sole point is above the slope (negative: sunk into it).
func _sole_gaps(body: BodyMesh) -> Array[float]:
	var gaps: Array[float] = []
	for foot: int in [BodyParts.Bone.L_FOOT, BodyParts.Bone.R_FOOT]:
		var pose := body.skeleton.global_transform * body.skeleton.get_bone_global_pose(foot)
		var lowest := INF
		for p: Vector3 in [Vector3(0, -BodyParts.ANKLE_HEIGHT, 0.06), Vector3(0, -BodyParts.ANKLE_HEIGHT, -0.2)]:
			var at := pose * p
			lowest = minf(lowest, at.y - at.x * tan(deg_to_rad(SLOPE_DEG)))
		gaps.append(lowest)
	return gaps


func _standing(mask: int) -> BodyMesh:
	var body := BodyMesh.build(3)
	body.ground_mask = mask
	add_child_autofree(body)
	await wait_physics_frames(30)
	return body


func test_both_soles_stand_on_a_side_slope() -> void:
	var body: BodyMesh = await _standing(Layers.WORLD)
	for gap in _sole_gaps(body):
		assert_almost_eq(gap, 0.0, 0.025, "sole on the slope")


func test_without_a_mask_the_feet_stay_level() -> void:
	var body: BodyMesh = await _standing(0)
	var gaps := _sole_gaps(body)
	assert_gt(absf(gaps[0] - gaps[1]), 0.08, "one sole floats, one sinks: the mask is what plants them")


func test_ground_steeper_than_a_wall_neither_errors_nor_tips_the_feet() -> void:
	var body := BodyMesh.build(3)
	body.ground_mask = Layers.WORLD
	add_child_autofree(body)
	await wait_physics_frames(2)
	# A tipped body over odd ground: the probe reports a sideways and an upside-down normal.
	body.rotation.z = 1.2
	body._ground_normal_goal = [Vector3(0, 0, -1), Vector3(0.1, -0.99, 0).normalized()]
	for i in 30:
		body._process(1.0 / 60.0)
	# And ground all but level, which Vector3.slerp cannot turn toward without a bad axis.
	body.rotation.z = 0.0
	var almost_up := Vector3(0, 1, -2e-4).normalized()
	body._ground_normal_goal = [almost_up, almost_up]
	body._foot_normal = [almost_up, almost_up]
	for i in 30:
		body._process(1.0 / 60.0)
	for foot: int in [BodyParts.Bone.L_FOOT, BodyParts.Bone.R_FOOT]:
		var q := body.skeleton.get_bone_pose_rotation(foot)
		assert_true(q.is_finite() and q.is_normalized(), "foot pose stays a rotation")
