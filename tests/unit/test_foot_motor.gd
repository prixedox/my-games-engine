extends GutTest

const DT := 1.0 / 60.0


func _run(vel: Vector3, wish: Vector3, gait: int, on_floor: bool, steps: int) -> Vector3:
	for i in steps:
		vel = FootMotor.step(vel, wish, gait, on_floor, false, DT)
		if on_floor:
			vel.y = 0.0
	return vel


func test_reaches_run_speed() -> void:
	var v := _run(Vector3.ZERO, Vector3.RIGHT, FootMotor.Gait.RUN, true, 60)
	assert_almost_eq(Vector2(v.x, v.z).length(), 4.6, 0.05)


func test_stops_when_no_input() -> void:
	var v := _run(Vector3(4.6, 0, 0), Vector3.ZERO, FootMotor.Gait.RUN, true, 30)
	assert_almost_eq(v.x, 0.0, 0.001)


func test_sprint_faster_than_run() -> void:
	var run := _run(Vector3.ZERO, Vector3.RIGHT, FootMotor.Gait.RUN, true, 120)
	var sprint := _run(Vector3.ZERO, Vector3.RIGHT, FootMotor.Gait.SPRINT, true, 120)
	var walk := _run(Vector3.ZERO, Vector3.RIGHT, FootMotor.Gait.WALK, true, 120)
	assert_almost_eq(sprint.x, 7.2, 0.05)
	assert_almost_eq(walk.x, 1.8, 0.05)
	assert_gt(sprint.x, run.x)


func test_jump_only_on_floor() -> void:
	assert_almost_eq(FootMotor.step(Vector3.ZERO, Vector3.ZERO, FootMotor.Gait.RUN, true, true, DT).y, 6.0 - 19.6 * DT, 0.001)
	assert_lt(FootMotor.step(Vector3.ZERO, Vector3.ZERO, FootMotor.Gait.RUN, false, true, DT).y, 0.0)


func test_gravity_in_air() -> void:
	var v := FootMotor.step(Vector3.ZERO, Vector3.ZERO, FootMotor.Gait.RUN, false, false, DT)
	assert_almost_eq(v.y, -19.6 * DT, 0.0001)


func test_air_control_reduced() -> void:
	var ground := FootMotor.step(Vector3.ZERO, Vector3.RIGHT, FootMotor.Gait.RUN, true, false, DT)
	var air := FootMotor.step(Vector3.ZERO, Vector3.RIGHT, FootMotor.Gait.RUN, false, false, DT)
	assert_almost_eq(air.x, ground.x * 0.3, 0.001)
