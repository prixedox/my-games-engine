extends GutTest


func test_armour_absorbs_sixty_percent() -> void:
	var h := Health.new()
	h.add_armour(50)
	var lost := h.damage(20)
	assert_almost_eq(h.armour, 38.0, 0.001)
	assert_almost_eq(h.hp, 92.0, 0.001)
	assert_almost_eq(lost, 8.0, 0.001)


func test_armour_runs_out_mid_hit() -> void:
	var h := Health.new()
	h.add_armour(6)
	h.damage(20)
	# 60 % of 20 is 12, but only 6 armour remains: it soaks 6, health takes the other 14.
	assert_eq(h.armour, 0.0)
	assert_almost_eq(h.hp, 86.0, 0.001)


func test_death_at_zero() -> void:
	var h := Health.new()
	h.damage(150)
	assert_eq(h.hp, 0.0)
	assert_true(h.is_dead())


func test_heal_capped() -> void:
	var h := Health.new()
	h.damage(30)
	h.heal(50)
	assert_eq(h.hp, 100.0)
	h.add_armour(80)
	h.add_armour(80)
	assert_eq(h.armour, 100.0)


func test_reset() -> void:
	var h := Health.new()
	h.add_armour(40)
	h.damage(500)
	h.reset()
	assert_eq(h.hp, 100.0)
	assert_eq(h.armour, 0.0)
	assert_false(h.is_dead())
