extends GutTest


func _marks() -> SkidMarks:
	var m := SkidMarks.new()
	add_child_autofree(m)
	return m


func test_lays_strips_between_points() -> void:
	var m := _marks()
	m.add(Vector3(0, 0, 0), Vector3(0, 0, -1), Vector3.UP)
	m.add(Vector3(0, 0, -1), Vector3(0.2, 0, -2), Vector3.UP)
	assert_eq(m.count(), 2)
	var strip := m.strip(0)
	assert_almost_eq(strip.origin, Vector3(0, SkidMarks.LIFT, -0.5), Vector3.ONE * 0.001)
	assert_almost_eq(strip.basis.z.length(), 1.0, 0.001, "as long as the gap it spans")
	assert_almost_eq(strip.basis.x.length(), SkidMarks.WIDTH, 0.001)


func test_ignores_a_wheel_that_has_not_moved() -> void:
	var m := _marks()
	m.add(Vector3.ONE, Vector3.ONE, Vector3.UP)
	assert_eq(m.count(), 0)


func test_reuses_the_oldest_strips_past_the_cap() -> void:
	var m := _marks()
	for i in SkidMarks.MAX_MARKS + 10:
		m.add(Vector3(0, 0, -i), Vector3(0, 0, -i - 1), Vector3.UP)
	assert_eq(m.count(), SkidMarks.MAX_MARKS)
	assert_almost_eq(m.strip(0).origin.z, -(SkidMarks.MAX_MARKS + 0.5), 0.001, "slot 0 holds a new strip")


func test_strips_fade_out() -> void:
	var m := _marks()
	m.add(Vector3.ZERO, Vector3(0, 0, -1), Vector3.UP)
	assert_almost_eq(m.alpha(0), SkidMarks.ALPHA, 0.01)
	m._process(SkidMarks.LIFETIME / 2.0)
	assert_almost_eq(m.alpha(0), SkidMarks.ALPHA / 2.0, 0.02)
	m._process(SkidMarks.LIFETIME)
	assert_almost_eq(m.alpha(0), 0.0, 0.001)
