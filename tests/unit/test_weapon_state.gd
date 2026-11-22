extends GutTest

const DT := 1.0 / 60.0


func _pistol(reserve := 24) -> WeaponState:
	var w := WeaponState.new(WeaponSpecs.get_spec(&"pistol"))
	w.add_ammo(12 + reserve)
	return w


func _wait(w: WeaponState, seconds: float) -> void:
	for i in roundi(seconds / DT):
		w.tick(DT)


func test_cooldown_between_shots() -> void:
	var w := _pistol()
	assert_true(w.fire())
	assert_false(w.fire(), "too soon")
	_wait(w, 0.26)
	assert_true(w.fire())


func test_magazine_empties() -> void:
	var w := _pistol(0)
	for i in 12:
		assert_true(w.fire(), "shot %d" % i)
		_wait(w, 0.26)
	assert_eq(w.ammo_in_mag, 0)
	assert_false(w.fire(), "dry with no reserve")
	assert_false(w.is_reloading())


func test_empty_fire_starts_reload() -> void:
	var w := _pistol(5)
	for i in 12:
		w.fire()
		_wait(w, 0.26)
	assert_false(w.fire())
	assert_true(w.is_reloading())
	_wait(w, 1.7)
	assert_eq(w.ammo_in_mag, 5)
	assert_eq(w.reserve, 0)


func test_reload_fills_from_reserve() -> void:
	var w := _pistol(24)
	for i in 4:
		w.fire()
		_wait(w, 0.26)
	assert_true(w.start_reload())
	assert_false(w.fire(), "no shooting mid-reload")
	_wait(w, 1.7)
	assert_eq(w.ammo_in_mag, 12)
	assert_eq(w.reserve, 20)


func test_switch_cancels_reload_keeps_ammo() -> void:
	var w := _pistol(24)
	for i in 4:
		w.fire()
		_wait(w, 0.26)
	w.start_reload()
	_wait(w, 0.5)
	w.cancel_reload()
	assert_false(w.is_reloading())
	assert_eq(w.ammo_in_mag, 8)
	assert_eq(w.reserve, 24)


func test_full_magazine_does_not_reload() -> void:
	assert_false(_pistol().start_reload())


func test_melee_never_runs_dry() -> void:
	var w := WeaponState.new(WeaponSpecs.get_spec(&"bat"))
	for i in 50:
		assert_true(w.fire())
		_wait(w, 0.76)


func test_a_burst_climbs_and_settles_between_bursts() -> void:
	var w := WeaponState.new(WeaponSpecs.get_spec(&"vosa"))
	w.add_ammo(60)
	var shots := 0
	for i in roundi(0.8 / DT):
		w.tick(DT)
		if w.fire():
			shots += 1
			if shots == 1:
				assert_eq(w.shot_climb, 0.0, "the first round flies true")
	assert_gt(shots, 9, "fires fast while held")
	assert_gt(w.climb, 3.0, "the muzzle climbs during the burst")
	assert_gt(w.shot_climb, 2.0, "and later rounds fly with it")
	assert_lte(w.climb, w.spec.climb_max, "up to a cap")
	_wait(w, 1.0)
	assert_eq(w.climb, 0.0, "and settles when the trigger is let go")


func test_shotgun_empties_in_two_and_reloads_slowly() -> void:
	var w := WeaponState.new(WeaponSpecs.get_spec(&"shotgun"))
	w.add_ammo(8)
	assert_true(w.fire())
	_wait(w, 0.35)
	assert_true(w.fire())
	_wait(w, 0.35)
	assert_false(w.fire(), "a dry pull breaks it open to reload")
	assert_true(w.is_reloading())
	_wait(w, 2.0)
	assert_true(w.is_reloading(), "still loading shells")
	_wait(w, 0.5)
	assert_eq(w.ammo_in_mag, 2)
