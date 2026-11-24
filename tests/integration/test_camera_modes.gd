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
