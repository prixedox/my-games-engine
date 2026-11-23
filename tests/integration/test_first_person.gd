extends GutTest
## The player seen from its own eyes, and back to the camera behind it.

var _player: Player
var _camera: FollowCamera


func before_each() -> void:
	var floor := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(40, 1, 40)
	floor.add_child(shape)
	floor.position.y = -0.5
	add_child_autofree(floor)
	_camera = FollowCamera.new()
	add_child_autofree(_camera)
	_player = Player.new()
	_player.camera_yaw_source = _camera.yaw_pivot
	add_child_autofree(_player)
	_player.global_position = Vector3(0, 0.05, 0)
	_camera.follow(_player)
	_camera.first_person(_player)
	await wait_physics_frames(10)


func after_each() -> void:
	Input.action_release("move_right")


func test_view_sits_at_the_eyes() -> void:
	await wait_process_frames(2)
	var eye := _player.eye_position()
	assert_almost_eq(_camera.camera.global_position, eye, Vector3.ONE * 0.01, "camera at the eyes")
	assert_between(eye.y, 1.5, 1.85, "eyes at standing height")


func test_head_is_hidden_only_in_first_person() -> void:
	var sk: Skeleton3D = _player.get_node("BodyMesh/Skeleton")
	var head := BodyParts.Bone.HEAD
	assert_lt(sk.get_bone_pose_scale(head).x, 0.01, "head collapsed in first person")
	_camera.third_person()
	assert_eq(sk.get_bone_pose_scale(head), Vector3.ONE, "head back in third person")
	assert_false(_player.first_person)


func test_strafe_keeps_facing_the_view() -> void:
	_camera.yaw = 0.7
	Input.action_press("move_right")
	await wait_physics_frames(40)
	assert_almost_eq(_player.facing().angle_to(-_camera.yaw_pivot.global_basis.z), 0.0, 0.02, "body faces the view")
	var flat := Vector3(_player.velocity.x, 0, _player.velocity.z)
	assert_almost_eq(absf(flat.normalized().dot(_player.facing())), 0.0, 0.05, "moves sideways, not forward")


func test_pitch_range_follows_the_mode() -> void:
	_camera.pitch = deg_to_rad(-89.0)
	assert_almost_eq(_camera.pitch, deg_to_rad(FollowCamera.FP_PITCH_MIN_DEG), 0.001)
	_camera.third_person()
	assert_almost_eq(_camera.pitch, deg_to_rad(FollowCamera.PITCH_MIN_DEG), 0.001, "clamped back into the orbit range")
