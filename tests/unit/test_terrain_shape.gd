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


## Worst rise over run between neighbouring samples `step` metres apart along `a` -> `b`.
func _worst_grade(t: TerrainShape, a: Vector2, b: Vector2, step: float) -> float:
	var worst := 0.0
	var n := maxi(int(a.distance_to(b) / step), 1)
	for s in n:
		var p := a.lerp(b, float(s) / n)
		var q := a.lerp(b, float(s + 1) / n)
		worst = maxf(worst, absf(t.height_at(q) - t.height_at(p)) / p.distance_to(q))
	return worst


func test_a_chain_of_short_pieces_climbs_smoothly() -> void:
	var t := TerrainShape.new(1991)
	t.add_ridge(PackedVector2Array([Vector2(0, 300), Vector2(1000, 300)]), 60.0, 500.0)
	var roads: Array[Dictionary] = []
	var y := 600.0
	while y > 300.0:
		# 20 m pieces end to end, each kinked a little off the last.
		roads.append({from = Vector2(500 + 3.0 * (int(y) % 40 - 20) / 20.0, y), to = Vector2(500 + 3.0 * (int(y - 20) % 40 - 20) / 20.0, y - 20.0), width = 7.0})
		y -= 20.0
	t.grade(roads)
	var worst := 0.0
	for r: Dictionary in roads:
		worst = maxf(worst, _worst_grade(t, r.from, r.to, 4.0))
	gut.p("chain worst grade %.3f" % worst)
	assert_lte(worst, TerrainShape.ROAD_GRADE + TerrainShape.GRADE_READ_SLACK, "no step where one piece hands over to the next")


func test_a_hairpin_climbs_smoothly_round_its_corner() -> void:
	var t := TerrainShape.new(5)
	t.add_ridge(PackedVector2Array([Vector2(0, 300), Vector2(1000, 300)]), 40.0, 400.0)
	var corner := Vector2(500, 160)
	var leg_in := corner - Vector2(cos(deg_to_rad(40.0)), sin(deg_to_rad(40.0))) * 80.0
	var leg_out := corner + Vector2(cos(deg_to_rad(140.0)), sin(deg_to_rad(140.0))) * 80.0
	var roads: Array[Dictionary] = [
		{from = leg_in, to = corner, width = 7.0},
		{from = corner, to = leg_out, width = 7.0},
	]
	t.grade(roads)
	var worst := maxf(_worst_grade(t, leg_in, corner, 2.0), _worst_grade(t, corner, leg_out, 2.0))
	# Across the inside of the bend, between the legs, the ground runs on without a step.
	var bisector := Vector2(cos(deg_to_rad(90.0)), sin(deg_to_rad(90.0)))
	var across := 0.0
	for along: float in [4.0, 8.0, 12.0]:
		var mid := corner - bisector * along
		var side := Vector2(-bisector.y, bisector.x)
		across = maxf(across, _worst_grade(t, mid - side * 6.0, mid + side * 6.0, 1.0))
	gut.p("hairpin worst grade %.3f along, %.3f across the bend" % [worst, across])
	assert_lte(worst, TerrainShape.ROAD_GRADE + TerrainShape.GRADE_READ_SLACK, "along both legs and round the corner")
	assert_lt(across, 0.12, "no step between the legs")
