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


func test_standing_jump_leaves_at_once() -> void:
	var f := await _frames_until_airborne()
	assert_between(f, 1, 3, "no wait between the press and the jump")


func test_running_jump_leaves_at_once() -> void:
	Input.action_press("move_forward")
	await wait_physics_frames(60)
	var f := await _frames_until_airborne()
	assert_between(f, 1, 3, "leaves off the stride")


## Two steep slopes in a V hold the player up. Godot counts their combined normal as floor, so the
## floor limit is narrowed here to leave the player wedged off the floor, as on rougher geometry.
func test_a_player_wedged_off_the_floor_stops_holding_the_falling_pose() -> void:
	_player.floor_max_angle = deg_to_rad(0.5)
	for side: float in [-1.0, 1.0]:
		var wall := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		(shape.shape as BoxShape3D).size = Vector3(4, 0.2, 4)
		wall.add_child(shape)
		wall.position = Vector3(side * 0.9, 2.5, 10)
		wall.rotation.z = side * deg_to_rad(65.0 if side < 0.0 else 75.0)
		add_child_autofree(wall)
	_player.global_position = Vector3(0, 4.5, 10)
	await wait_physics_frames(90)
	assert_false(_player.is_on_floor(), "set-up: stuck in the V, not standing")
	assert_gt(_player.global_position.y, 0.5, "set-up: held up by the slopes")
	assert_false(_player._body.airborne, "standing pose, not the fall")


func test_the_jump_apex_keeps_the_air_pose() -> void:
	Input.action_press("jump")
	var flickered := false
	for i in 60:
		await wait_physics_frames(1)
		Input.action_release("jump")
		if i > 3 and not _player.is_on_floor() and not _player._body.airborne:
			flickered = true
	assert_false(flickered, "never drops the air pose mid-jump")
