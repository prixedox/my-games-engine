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
	var rest := view.gun_transform()
	view.kick()
	view._process(1.0 / 60.0)
	assert_gt(-view.gun_transform().basis.z.y, -rest.basis.z.y + 0.05, "muzzle (-Z) up")
	for i in 60:
		view._process(1.0 / 60.0)
	assert_almost_eq(view.gun_transform().origin, rest.origin, Vector3.ONE * 0.002, "back at the hip")


func test_aiming_in_first_person_keeps_the_body_arms_down() -> void:
	_camera.first_person(_player)
	_player.set_aiming(true)
	assert_false(_player._body.aim_pose)
	_camera.third_person()
	assert_true(_player._body.aim_pose, "raised again for the view from behind")


func _wrist(view: ViewModel, bone: int) -> Vector3:
	var arms: BodyMesh = view.get_node("Arms")
	return arms.skeleton.global_transform * arms.skeleton.get_bone_global_pose(bone).origin


func test_the_players_own_hands_hold_the_gun() -> void:
	_camera.first_person(_player)
	_arsenal.give(&"samopal", 30)
	_arsenal.select(&"samopal")
	await wait_physics_frames(2)
	await wait_process_frames(2)
	var view := _view()
	var gun: Node3D = view.get_node("Gun").get_child(0)
	var grip := gun.global_transform * ViewModel.MESH_IN_HAND.affine_inverse().origin
	assert_almost_eq(_wrist(view, BodyParts.Bone.R_HAND), grip, Vector3.ONE * 0.01, "right wrist at the grip")
	var fore_end: Vector3 = gun.global_transform * (Vector3(ViewModel.SUPPORT[&"long"]) + ViewModel.MESH_IN_HAND.affine_inverse().origin)
	assert_almost_eq(_wrist(view, BodyParts.Bone.L_HAND), fore_end, Vector3.ONE * 0.02, "left wrist under the fore-end")
	Input.action_press("aim")
	await wait_physics_frames(2)
	await wait_process_frames(40)
	Input.action_release("aim")
	grip = gun.global_transform * ViewModel.MESH_IN_HAND.affine_inverse().origin
	fore_end = gun.global_transform * (Vector3(ViewModel.SUPPORT[&"long"]) + ViewModel.MESH_IN_HAND.affine_inverse().origin)
	assert_almost_eq(_wrist(view, BodyParts.Bone.R_HAND), grip, Vector3.ONE * 0.01, "on the sights too")
	assert_almost_eq(_wrist(view, BodyParts.Bone.L_HAND), fore_end, Vector3.ONE * 0.02, "both hands")
	for g: GeometryInstance3D in view.get_node("Arms").find_children("*", "GeometryInstance3D", true, false):
		assert_eq(g.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "the near arms cast no shadow")


func test_a_registered_weapon_is_given_selected_fired_and_drawn() -> void:
	var spec := WeaponSpecs.get_spec(&"pistol")
	spec.erase("id")
	spec.name = "Taser"
	spec.looks = &"pistol"
	spec.group = 1
	assert_true(WeaponSpecs.register(&"test_taser", spec))
	_arsenal.select(&"fists")
	_arsenal.give(&"test_taser", 6)
	_arsenal.select_group(1)
	assert_eq(_arsenal.current, &"pistol", "the slot's built-in comes first")
	_arsenal.select_group(1)
	assert_eq(_arsenal.current, &"test_taser", "pressed again, the slot steps on to it")
	await wait_physics_frames(2)
	var held: Node3D = _arsenal._held
	assert_eq(held.get_parent(), _player.right_hand(), "drawn in third person")
	assert_gt(held.find_children("*", "GeometryInstance3D", true, false).size(), 0)
	_camera.first_person(_player)
	await wait_physics_frames(2)
	assert_eq(_view().weapon, &"test_taser")
	assert_gt(_view().find_children("*", "GeometryInstance3D", true, false).size(), 0, "drawn in first person")
	var loaded: int = _arsenal.states[&"test_taser"].ammo_in_mag
	watch_signals(_arsenal)
	Input.action_press("fire")
	await wait_physics_frames(2)
	Input.action_release("fire")
	assert_signal_emitted(_arsenal, "fired")
	assert_eq(_arsenal.states[&"test_taser"].ammo_in_mag, loaded - 1)
	WeaponSpecs._added.clear()
