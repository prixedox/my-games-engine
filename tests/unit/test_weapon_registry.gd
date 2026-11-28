extends GutTest
## A game's own weapons beside the built-in ones.

const CARBINE := &"test_carbine"


func _carbine() -> Dictionary:
	var spec := WeaponSpecs.get_spec(&"samopal")
	spec.erase("id")
	spec.name = "Carbine"
	spec.damage = 20.0
	spec.looks = &"samopal"
	spec.group = 4
	return spec


func after_each() -> void:
	WeaponSpecs._added.clear()


func test_a_registered_weapon_joins_the_order_and_its_slot() -> void:
	assert_true(WeaponSpecs.register(CARBINE, _carbine()))
	assert_eq(WeaponSpecs.order().back(), CARBINE)
	assert_true(CARBINE in WeaponSpecs.groups()[4])
	assert_eq(WeaponSpecs.group_of(CARBINE), 4)
	assert_eq(WeaponSpecs.get_spec(CARBINE).name, "Carbine")
	assert_eq(WeaponSpecs.get_spec(CARBINE).id, CARBINE)
	assert_false(CARBINE in WeaponSpecs.GROUPS[4], "the built-in groups stay as they are")


func test_it_is_drawn_and_heard_as_what_it_looks_like() -> void:
	WeaponSpecs.register(CARBINE, _carbine())
	assert_eq(WeaponSpecs.look_of(CARBINE), &"samopal")
	assert_eq(WeaponSpecs.sound_id(CARBINE), &"samopal")
	assert_true(WeaponSpecs.is_two_handed(CARBINE))
	assert_eq(WeaponSpecs.look_of(&"fists"), &"fists", "an id with no spec stays itself")
	var mesh := WeaponMeshes.held(CARBINE)
	assert_eq(mesh.name, "Held_samopal")
	mesh.free()


func test_a_borrowed_sound_goes_through_the_look() -> void:
	var club := WeaponSpecs.get_spec(&"crowbar")
	club.erase("id")
	club.looks = &"crowbar"
	club.group = 0
	WeaponSpecs.register(&"test_pipe", club)
	assert_eq(WeaponSpecs.sound_id(&"test_pipe"), &"bat", "the crowbar sounds like the bat")


func test_a_new_weapon_needs_a_look_and_a_slot() -> void:
	for key in ["looks", "group"]:
		var spec := _carbine()
		spec.erase(key)
		assert_false(WeaponSpecs.register(CARBINE, spec))
		assert_push_error("needs '%s'" % key)
	var spec := _carbine()
	spec.group = WeaponSpecs.GROUPS.size()
	assert_false(WeaponSpecs.register(CARBINE, spec))
	assert_push_error("is not a slot")
	spec = _carbine()
	spec.looks = &"bazooka"
	assert_false(WeaponSpecs.register(CARBINE, spec))
	assert_push_error("not a built-in weapon")
	spec = _carbine()
	spec.looks = &"bat"
	assert_false(WeaponSpecs.register(CARBINE, spec))
	assert_push_error("looks like 'bat'")
	assert_false(CARBINE in WeaponSpecs.order())


func test_a_game_renames_a_built_in() -> void:
	var pistol := WeaponSpecs.get_spec(&"pistol")
	pistol.erase("id")
	pistol.name = "Pistol"
	assert_true(WeaponSpecs.register(&"pistol", pistol))
	assert_eq(WeaponSpecs.get_spec(&"pistol").name, "Pistol")
	assert_eq(WeaponSpecs.order().count(&"pistol"), 1)
	assert_eq(WeaponSpecs.group_of(&"pistol"), 1)
	pistol.looks = &"sokol"
	assert_false(WeaponSpecs.register(&"pistol", pistol))
	assert_push_error("keeps its own look and slot")


func test_a_registered_weapon_can_lie_in_the_layout_as_a_pickup() -> void:
	WeaponSpecs.register(CARBINE, _carbine())
	var l := EstateLayout.new()
	l.spawn = Vector3(100, 0, 100)
	l.pickups.append({kind = CARBINE, pos = Vector2(200, 200)})
	assert_eq(l.validate(), "", "a registered weapon is a pickup kind")
	l.pickups[0].kind = &"test_unknown"
	assert_string_contains(l.validate(), "unknown kind 'test_unknown'")
	var p := PickupBuilder.build({kind = CARBINE, pos = Vector2.ZERO})
	autofree(p)
	assert_not_null(p.get_node("Spinner/Held_samopal"), "drawn as the gun it looks like")
