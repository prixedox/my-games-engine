extends GutTest
## Lock-on and the chase view.

var _camera: FollowCamera


func before_each() -> void:
	_camera = FollowCamera.new()
	add_child_autofree(_camera)


func test_lock_turns_the_yaw_to_the_target_and_leaves_pitch_to_the_mouse() -> void:
	var target := Node3D.new()
	add_child_autofree(target)
	target.global_position = Vector3(10, 0, 0)
	_camera.lock_on(target)
	await wait_physics_frames(60)
	var ahead := -_camera.yaw_pivot.global_basis.z
	assert_almost_eq(ahead.normalized().dot(Vector3.RIGHT), 1.0, 0.01, "faces the target")
	var yaw := _camera.yaw
	var pitch := _camera.pitch
	_camera.look(Vector2(200, 50))
	assert_eq(_camera.yaw, yaw, "the mouse does not turn a locked view")
	assert_lt(_camera.pitch, pitch, "but still aims up and down")


func test_a_freed_target_breaks_the_lock() -> void:
	var target := Node3D.new()
	add_child(target)
	_camera.lock_on(target)
	target.free()
	await wait_physics_frames(2)
	assert_false(_camera.is_locked())


func test_chase_swings_behind_the_heading_and_ignores_the_mouse() -> void:
	var ship := StaticBody3D.new()
	add_child_autofree(ship)
	ship.rotation.y = 2.0
	_camera.chase(ship, 3.0, 16.0)
	await wait_physics_frames(90)
	assert_almost_eq(angle_difference(_camera.yaw, 2.0), 0.0, 0.02, "behind the ship")
	var yaw := _camera.yaw
	_camera.look(Vector2(300, 0))
	assert_eq(_camera.yaw, yaw, "the mouse steers the ship, not the view")
	_camera.third_person()
	assert_false(_camera.is_chasing())


func test_a_punch_nudges_and_narrows_the_view_then_eases_back_without_building_up() -> void:
	var target := Node3D.new()
	add_child_autofree(target)
	_camera.follow(target)
	await wait_physics_frames(30)
	var rest := _camera.camera.fov
	_camera.punch(0.24, 10.0)
	await wait_physics_frames(1)
	assert_gt(_camera.camera.h_offset, 0.15, "pushed to the right")
	assert_lt(_camera.camera.fov, rest - 7.0, "narrowed")
	for i in 3:
		_camera.punch(-0.24, 10.0)
		await wait_physics_frames(2)
	assert_lt(_camera.camera.h_offset, 0.0, "a blow the other way swings it left")
	await wait_physics_frames(60)
	assert_almost_eq(_camera.camera.h_offset, 0.0, 0.01, "back in the middle")
	assert_almost_eq(_camera.camera.fov, rest, 0.1, "and the view back to its width, the kicks not fed into the easing")


func test_a_teleported_target_takes_the_view_with_it_at_once() -> void:
	var target := Node3D.new()
	add_child_autofree(target)
	_camera.follow(target)
	await wait_physics_frames(20)
	var fov := _camera.camera.fov
	target.global_position = Vector3(300, 0, -200)
	await wait_physics_frames(1)
	assert_almost_eq(_camera.global_position, target.global_position + Vector3.UP * _camera.target_height, Vector3.ONE * 0.01, "there in one frame")
	assert_almost_eq(_camera.camera.fov, fov, 0.01, "the jump is not taken for speed")


func test_a_target_flying_fast_and_steady_is_followed_not_snapped() -> void:
	var target := Node3D.new()
	add_child_autofree(target)
	_camera.follow(target)
	_camera.set_physics_process(false)
	for i in 20:
		target.global_position += Vector3(0, 0, -15.0)
		_camera._physics_process(1.0 / 60.0)
	var behind := _camera.global_position.distance_to(target.global_position + Vector3.UP * _camera.target_height)
	assert_gt(behind, 1.0, "the view lags a ship at 900 m/s as it always did")
	assert_gt(_camera.camera.fov, FollowCamera.FOV_DEG + 5.0, "and widens with the speed")


func test_the_right_stick_turns_the_view() -> void:
	var cam := FollowCamera.new()
	add_child_autofree(cam)
	var yaw := cam.yaw
	var pitch := cam.pitch
	Input.action_press("look_right", 1.0)
	Input.action_press("look_down", 0.5)
	for k in 30:
		await get_tree().process_frame
	Input.action_release("look_right")
	Input.action_release("look_down")
	assert_lt(cam.yaw, yaw - 0.5, "full right turns right, about STICK_RADIANS_PER_S")
	assert_lt(cam.pitch, pitch - 0.1, "half down looks down")
	var still := cam.yaw
	await get_tree().process_frame
	assert_eq(cam.yaw, still, "a centred stick leaves the view alone")
