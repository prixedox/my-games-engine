extends GutTest

var d: CarDamage


func before_each() -> void:
	d = CarDamage.new()


func test_small_bump_no_damage() -> void:
	d.impact(3.9)
	assert_eq(d.health, 100.0)
	assert_eq(d.state(), CarDamage.State.OK)


func test_hard_hit_damages() -> void:
	d.impact(10.0)
	assert_almost_eq(d.health, 64.0, 0.001)


func test_smoking_threshold() -> void:
	d.impact(4.0 + 61.0 / 6.0)
	assert_eq(d.state(), CarDamage.State.SMOKING)


func test_wreck_at_zero_and_stays() -> void:
	d.impact(100.0)
	assert_eq(d.health, 0.0)
	assert_eq(d.state(), CarDamage.State.WRECKED)
	d.impact(1.0)
	assert_eq(d.state(), CarDamage.State.WRECKED)


func test_wreck_and_repair() -> void:
	d.wreck()
	assert_eq(d.state(), CarDamage.State.WRECKED)
	d.repair()
	assert_eq(d.health, 100.0)
	assert_eq(d.state(), CarDamage.State.OK)
