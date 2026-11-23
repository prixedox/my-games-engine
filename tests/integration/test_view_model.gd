extends GutTest
## The weapon drawn close to the eye in first person.

var _player: Player
var _camera: FollowCamera
var _arsenal: Arsenal


func before_each() -> void:
	_camera = FollowCamera.new()
	add_child_autofree(_camera)
	_player = Player.new()
	_player.camera_yaw_source = _camera.yaw_pivot
	add_child_autofree(_player)
	_camera.follow(_player)
	_arsenal = Arsenal.new()
	add_child_autofree(_arsenal)
	_arsenal.setup(_player, _camera)
	_arsenal.give(&"pistol", 12)
	_arsenal.select(&"pistol")


func _view() -> ViewModel:
	return _camera.camera.get_node("ViewModel")


func _casts(root: Node) -> Array:
	return root.find_children("*", "GeometryInstance3D", true, false).map(func(g: GeometryInstance3D) -> int: return g.cast_shadow)


func test_first_person_draws_the_weapon_and_leaves_the_hand_copy_to_the_shadow() -> void:
	_camera.first_person(_player)
	await wait_physics_frames(2)
	assert_true(_view().visible)
	assert_eq(_view().weapon, &"pistol")
	var hand_copy: Node3D = _player.right_hand().get_node("Held_pistol")
	for cast: int in _casts(hand_copy):
		assert_eq(cast, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
	for cast: int in _casts(_view()):
		assert_eq(cast, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "the near copy casts none")


func test_third_person_hides_it_again() -> void:
	_camera.first_person(_player)
	await wait_physics_frames(2)
	_camera.third_person()
	await wait_physics_frames(2)
	assert_false(_view().visible)
	for cast: int in _casts(_player.right_hand().get_node("Held_pistol")):
		assert_eq(cast, GeometryInstance3D.SHADOW_CASTING_SETTING_ON)


func test_a_shot_kicks_up_and_settles() -> void:
	var view := ViewModel.new()
	add_child_autofree(view)
	view.show_weapon(&"pistol")
	view._process(0.1)
	var rest := view.transform
	view.kick()
	view._process(1.0 / 60.0)
	assert_gt(-view.transform.basis.z.y, -rest.basis.z.y + 0.05, "muzzle (-Z) up")
	for i in 60:
		view._process(1.0 / 60.0)
	assert_almost_eq(view.transform.origin, rest.origin, Vector3.ONE * 0.002, "back at the hip")


func test_aiming_in_first_person_keeps_the_body_arms_down() -> void:
	_camera.first_person(_player)
	_player.set_aiming(true)
	assert_false(_player._body.aim_pose)
	_camera.third_person()
	assert_true(_player._body.aim_pose, "raised again for the view from behind")
