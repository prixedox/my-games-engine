extends GutTest
## The countryside rises and falls; towns stay flat on their pads and roads climb gently.


func _shape() -> TerrainShape:
	var t := TerrainShape.new(5)
	t.add_ridge(PackedVector2Array([Vector2(0, 600), Vector2(1200, 600)]), 60.0, 250.0)
	t.add_pad(Rect2(100, 100, 300, 200), 0.0, 60.0)
	t.add_pad(Rect2(700, 900, 200, 200), 25.0, 80.0)
	t.add_cut(PackedVector2Array([Vector2(1000, 0), Vector2(1000, 1200)]), 20.0, 3.0)
	return t


func test_a_pad_is_flat_at_its_height_and_meets_the_land_without_a_step() -> void:
	var t := _shape()
	t.grade([] as Array[Dictionary])
	for p: Vector2 in [Vector2(110, 110), Vector2(250, 200), Vector2(395, 295)]:
		assert_almost_eq(t.height_at(p), 0.0, 0.001, "town pad at %s" % p)
	assert_almost_eq(t.height_at(Vector2(800, 1000)), 25.0, 0.001, "valley pad")
	var worst := 0.0
	for k in 120:
		var a := Vector2(400.0 - 20.0 + k, 200.0)
		worst = maxf(worst, absf(t.height_at(a + Vector2(1, 0)) - t.height_at(a)))
	assert_lt(worst, 0.3, "no step across the pad's edge")


func test_the_ridge_rises_and_the_cut_sinks_below_zero() -> void:
	var t := _shape()
	t.grade([] as Array[Dictionary])
	assert_gt(t.height_at(Vector2(600, 600)), 50.0, "the ridge's crest")
	assert_lt(t.height_at(Vector2(1000, 300)), 0.0, "the river bed")
	assert_almost_eq(t.height_at(Vector2(1000, 300)), -3.0, 0.01)


func test_a_road_over_the_ridge_never_climbs_more_than_its_grade() -> void:
	var t := _shape()
	var roads: Array[Dictionary] = [
		{from = Vector2(250, 300), to = Vector2(250, 1100), width = 7.0},
		{from = Vector2(250, 1100), to = Vector2(700, 1100), width = 7.0},
	]
	t.grade(roads)
	for road in roads:
		var length: float = road.from.distance_to(road.to)
		var prev := t.height_at(road.from)
		var worst := 0.0
		for k in range(1, int(length)):
			var h := t.height_at(road.from.lerp(road.to, k / length))
			worst = maxf(worst, absf(h - prev))
			prev = h
		assert_lte(worst, TerrainShape.ROAD_GRADE + 0.005, "road %s to %s, worst grade %.3f" % [road.from, road.to, worst])
	assert_almost_eq(t.height_at(Vector2(250, 300)), 0.0, 0.001, "the road leaves town at the pad's level")


func test_the_road_bed_is_level_across_and_blends_out_to_the_land() -> void:
	var t := _shape()
	t.grade([{from = Vector2(250, 300), to = Vector2(250, 1100), width = 7.0}] as Array[Dictionary])
	var at := 640.0
	var centre := t.height_at(Vector2(250, at))
	assert_almost_eq(t.height_at(Vector2(250 + 3.5 + TerrainShape.ROAD_VERGE - 0.5, at)), centre, 0.15, "level across road and verge")
	var far := Vector2(250 + 3.5 + TerrainShape.ROAD_VERGE + TerrainShape.GRID + TerrainShape.ROAD_BLEND + 8.0, at)
	assert_gt(absf(t.height_at(far) - centre), 1.0, "the ridge stands above the cutting beside it")


func test_height_at_is_cheap() -> void:
	var t := _shape()
	t.grade([] as Array[Dictionary])
	t.height_at(Vector2(10, 10))
	var start := Time.get_ticks_usec()
	for k in 2000:
		t.height_at(Vector2(10.0 + k * 0.1, 20.0))
	var per := float(Time.get_ticks_usec() - start) / 2000.0
	assert_lt(per, 10.0, "%.1f µs a call within a baked cell" % per)


func test_a_deep_cutting_has_banks_no_steeper_than_its_bank_run() -> void:
	var t := _shape()
	t.grade([{from = Vector2(250, 300), to = Vector2(250, 1100), width = 7.0}] as Array[Dictionary])
	var at := 600.0
	var depth := t.height_at(Vector2(600, at)) - t.height_at(Vector2(250, at))
	assert_gt(depth, 10.0, "the road runs well below the ridge here: a cutting")
	var worst := 0.0
	for k in range(0, 120):
		var x := 250.0 + 3.5 + TerrainShape.ROAD_VERGE + TerrainShape.GRID + k
		worst = maxf(worst, absf(t.height_at(Vector2(x + 1, at)) - t.height_at(Vector2(x, at))))
	assert_lte(worst, 1.0 / TerrainShape.BANK_RUN + 0.1, "bank slope %.2f" % worst)


func test_a_road_through_a_raised_pad_keeps_the_pad_flat() -> void:
	var t := TerrainShape.new(5)
	t.add_pad(Rect2(600, 100, 300, 240), 12.0, 60.0)
	var road := {from = Vector2(0, 200), to = Vector2(1200, 200), width = 7.0}
	t.grade([road] as Array[Dictionary])
	for x: float in [605.0, 700.0, 800.0, 895.0]:
		for z: float in [207.0, 215.0, 224.0, 200.0]:
			assert_almost_eq(t.height_at(Vector2(x, z)), 12.0, 0.01, "on the pad at (%.0f, %.0f)" % [x, z])
	var prev := t.height_at(Vector2(0, 200))
	var worst := 0.0
	for x in range(1, 1200):
		var h := t.height_at(Vector2(x, 200))
		worst = maxf(worst, absf(h - prev))
		prev = h
	assert_lte(worst, TerrainShape.ROAD_GRADE + 0.005, "the climb to the pad stays within the grade")


func test_pads_too_far_apart_in_height_for_the_grade_are_named() -> void:
	var t := TerrainShape.new(5)
	t.add_pad(Rect2(0, 100, 100, 200), 0.0, 20.0)
	t.add_pad(Rect2(200, 100, 100, 200), 30.0, 20.0)
	t.grade([{from = Vector2(50, 200), to = Vector2(250, 200), width = 7.0}] as Array[Dictionary])
	assert_push_error("too far apart in height")
