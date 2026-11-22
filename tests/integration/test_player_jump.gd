extends GutTest
## The player on a floor, jumping with the real input action.

var _player: Player


func before_each() -> void:
	var floor := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(40, 1, 40)
	floor.add_child(shape)
	floor.position.y = -0.5
	add_child_autofree(floor)
	_player = Player.new()
	add_child_autofree(_player)
	_player.global_position = Vector3(0, 0.05, 0)
	await wait_physics_frames(10)


func after_each() -> void:
	Input.action_release("jump")
	Input.action_release("move_forward")


## Physics frames from pressing jump until the player is off the floor.
func _frames_until_airborne() -> int:
	Input.action_press("jump")
	var start := Engine.get_physics_frames()
	for i in 60:
		await wait_physics_frames(1)
		Input.action_release("jump")
		if not _player.is_on_floor():
			return Engine.get_physics_frames() - start
	return -1


func test_standing_jump_crouches_before_it_leaves_the_ground() -> void:
	var f := await _frames_until_airborne()
	var hz := Engine.physics_ticks_per_second
	assert_between(f, int(Player.JUMP_WIND_UP_S * hz), int(Player.JUMP_WIND_UP_S * hz) + 3, "leaves after the crouch")


func test_running_jump_leaves_at_once() -> void:
	Input.action_press("move_forward")
	await wait_physics_frames(60)
	var f := await _frames_until_airborne()
	assert_between(f, 1, 3, "leaves off the stride")
