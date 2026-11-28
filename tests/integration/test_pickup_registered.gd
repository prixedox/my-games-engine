extends GutTest
## A game's registered weapon picked up off the street lands in the arsenal with its ammo.

const CARBINE := &"test_pickup_carbine"


func after_each() -> void:
	WeaponSpecs._added.clear()


func test_picking_up_a_registered_gun_gives_it_with_ammo() -> void:
	var spec := WeaponSpecs.get_spec(&"samopal")
	spec.erase("id")
	spec.name = "Carbine"
	spec.looks = &"samopal"
	spec.group = 4
	spec.pickup_ammo = 25
	assert_true(WeaponSpecs.register(CARBINE, spec))
	var camera := FollowCamera.new()
	add_child_autofree(camera)
	var player := Player.new()
	player.camera_yaw_source = camera.yaw_pivot
	add_child_autofree(player)
	var arsenal := Arsenal.new()
	add_child_autofree(arsenal)
	arsenal.setup(player, camera)
	var pickup := PickupBuilder.build({kind = CARBINE, pos = Vector2.ZERO})
	add_child_autofree(pickup)
	assert_true(pickup.take(player, arsenal))
	assert_true(CARBINE in arsenal.owned())
	assert_gt(arsenal.states[CARBINE].ammo_in_mag + arsenal.states[CARBINE].reserve, 0, "with its ammo")
