extends GutTest


func test_all_weapons_validate() -> void:
	for id: StringName in WeaponSpecs.ORDER:
		assert_eq(WeaponSpecs.validate(WeaponSpecs.get_spec(id)), "", "weapon %s" % id)


func test_unknown_weapon_errors() -> void:
	assert_eq(WeaponSpecs.get_spec(&"bazooka"), {})
	assert_push_error("unknown weapon 'bazooka'")


func test_validate_catches_missing_magazine() -> void:
	var spec := WeaponSpecs.get_spec(&"pistol")
	spec.erase("mag")
	assert_string_contains(WeaponSpecs.validate(spec), "mag")


func test_wallet_pay_and_penalise() -> void:
	var w := Wallet.new()
	assert_eq(w.money, 500)
	assert_true(w.pay(200))
	assert_eq(w.money, 300)
	assert_false(w.pay(400))
	assert_eq(w.money, 300)
	w.penalise(1000)
	assert_eq(w.money, 0)
	w.earn(50)
	assert_eq(w.money, 50)


func test_shotgun_pellets_lose_damage_with_distance() -> void:
	var spec := WeaponSpecs.get_spec(&"shotgun")
	assert_gt(spec.pellets, 4, "a spread of pellets")
	assert_eq(spec.mag, 2, "two barrels")
	assert_eq(WeaponSpecs.falloff(spec, 2.0), 1.0, "full damage up close")
	assert_almost_eq(WeaponSpecs.falloff(spec, spec.falloff_to), 0.2, 0.001, "a fifth at the far end")
	assert_almost_eq(WeaponSpecs.falloff(spec, 100.0), 0.2, 0.001, "never less")
	var last := 2.0
	for d in range(0, 30, 2):
		var f := WeaponSpecs.falloff(spec, d)
		assert_lte(f, last, "never grows with distance")
		last = f
	assert_eq(WeaponSpecs.falloff(WeaponSpecs.get_spec(&"pistol"), 70.0), 1.0, "a pistol round keeps its damage")


func test_only_the_vosa_and_the_rifle_are_automatic() -> void:
	for id: StringName in WeaponSpecs.ORDER:
		var auto := WeaponState.new(WeaponSpecs.get_spec(id)).is_automatic()
		assert_eq(auto, id in [&"vosa", &"samopal"], "%s automatic" % id)


func test_long_guns_are_two_handed() -> void:
	for id: StringName in WeaponSpecs.ORDER:
		assert_eq(WeaponSpecs.is_two_handed(id), id in [&"shotgun", &"samopal", &"bolt_rifle"], "%s two-handed" % id)


func test_every_weapon_sits_in_one_group_and_every_group_has_a_key() -> void:
	for g in WeaponSpecs.GROUPS.size():
		assert_true(InputMap.has_action("slot_%d" % (g + 1)), "a key for group %s" % [WeaponSpecs.GROUPS[g]])
	for id: StringName in WeaponSpecs.ORDER:
		var n := WeaponSpecs.GROUPS.filter(func(group: Array) -> bool: return id in group).size()
		assert_eq(n, 1, "%s is in exactly one group" % id)


func test_borrowed_sounds_fall_back_to_the_weapon_itself() -> void:
	assert_eq(WeaponSpecs.sound_id(&"crowbar"), &"bat")
	assert_eq(WeaponSpecs.sound_id(&"sokol"), &"sokol")


func test_every_gun_can_arm_an_enemy() -> void:
	for id: StringName in [&"pistol", &"shotgun", &"vosa", &"samopal"]:
		assert_true(WeaponSpecs.get_spec(id).has("enemy"), id)
	var spec := WeaponSpecs.get_spec(&"vosa")
	spec.enemy.erase("burst")
	assert_string_contains(WeaponSpecs.validate(spec), "burst")


func test_a_throw_takes_the_next_one_from_the_pocket() -> void:
	var s := WeaponState.new(WeaponSpecs.get_spec(&"grenade"))
	s.add_ammo(3)
	assert_eq(s.total(), 3)
	assert_true(s.is_thrown())
	assert_false(s.is_gun(), "dealers and ammo boxes do not restock grenades")
	assert_true(s.fire())
	assert_true(s.start_reload())
	s.tick(WeaponSpecs.get_spec(&"grenade").reload + 0.01)
	assert_eq(s.ammo_in_mag, 1, "the next grenade in hand")
	assert_eq(s.total(), 2)
