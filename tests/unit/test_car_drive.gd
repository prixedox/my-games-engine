extends GutTest

const DT := 1.0 / 60.0

var spec := CarSpecs.get_spec(&"hranatka")


func _cmd(throttle: float, brake: float, steer: float, handbrake: bool, speed: float, current_steer := 0.0) -> Dictionary:
	return CarDrive.command(spec, throttle, brake, steer, handbrake, speed, current_steer, DT)


func test_throttle_pushes_forward() -> void:
	var c := _cmd(1.0, 0.0, 0.0, false, 5.0)
	assert_almost_eq(c.engine_force, spec.engine_force, 0.001)
	assert_eq(c.front_brake, 0.0)
	assert_eq(c.rear_brake, 0.0)


func test_no_force_at_top_speed() -> void:
	assert_eq(_cmd(1.0, 0.0, 0.0, false, spec.top_speed).engine_force, 0.0)


func test_brake_while_moving_forward() -> void:
	var c := _cmd(0.0, 1.0, 0.0, false, 10.0)
	assert_eq(c.engine_force, 0.0)
	assert_eq(c.front_brake, CarDrive.FOOT_BRAKE)
	assert_eq(c.rear_brake, CarDrive.FOOT_BRAKE)


func test_reverse_from_standstill() -> void:
	var c := _cmd(0.0, 1.0, 0.0, false, 0.0)
	assert_almost_eq(c.engine_force, -spec.engine_force * CarDrive.REVERSE_FACTOR, 0.001)
	assert_eq(c.front_brake, 0.0)


func test_reverse_capped() -> void:
	assert_eq(_cmd(0.0, 1.0, 0.0, false, -spec.reverse_speed).engine_force, 0.0)


func test_throttle_while_rolling_back_brakes() -> void:
	var c := _cmd(1.0, 0.0, 0.0, false, -3.0)
	assert_eq(c.engine_force, 0.0)
	assert_eq(c.front_brake, CarDrive.FOOT_BRAKE)


func test_handbrake_rear_only() -> void:
	var c := _cmd(0.0, 0.0, 0.0, true, 10.0)
	assert_eq(c.rear_brake, CarDrive.HAND_BRAKE)
	assert_eq(c.front_brake, 0.0)


func test_steer_limit_falls_with_speed() -> void:
	assert_almost_eq(CarDrive.steer_limit(0.0), 0.55, 0.0001)
	assert_almost_eq(CarDrive.steer_limit(25.0), 0.1925, 0.0001)
	assert_almost_eq(CarDrive.steer_limit(40.0), 0.1925, 0.0001)


func test_steer_rate_limited() -> void:
	assert_almost_eq(_cmd(0.0, 0.0, 1.0, false, 0.0).steering, 0.05, 0.0001)
	assert_almost_eq(_cmd(0.0, 0.0, -1.0, false, 0.0, 0.3).steering, 0.25, 0.0001)


func test_brake_lamps_on_the_foot_brake() -> void:
	assert_true(_cmd(0.0, 1.0, 0.0, false, 10.0).brake_lamps)
	assert_false(_cmd(1.0, 0.0, 0.0, false, 10.0).brake_lamps)


func test_brake_lamps_while_held_on_the_handbrake_at_a_standstill() -> void:
	assert_true(_cmd(0.0, 0.0, 0.0, true, 0.0).brake_lamps)
	assert_false(_cmd(0.0, 0.0, 0.0, true, 10.0).brake_lamps, "a handbrake turn is not braking")


func test_reverse_lamps_whenever_the_pedal_means_reverse() -> void:
	assert_true(_cmd(0.0, 1.0, 0.0, false, 0.0).reverse_lamps)
	assert_true(_cmd(0.0, 1.0, 0.0, false, -spec.reverse_speed).reverse_lamps, "still lit at the reverse speed cap")
	assert_false(_cmd(0.0, 1.0, 0.0, false, 10.0).reverse_lamps, "braking while rolling forward")
	assert_false(_cmd(1.0, 0.0, 0.0, false, 0.0).reverse_lamps)
