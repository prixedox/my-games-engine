extends GutTest


## Two roads crossing through each other's middle, both running edge to edge.
func _crossing(offset := -1.0) -> EstateLayout:
	var l := EstateLayout.new()
	l.size = Vector2(200, 200)
	l.roads.append({from = Vector2(0, 100), to = Vector2(200, 100), width = 14.0})
	var avenue := {from = Vector2(100, 0), to = Vector2(100, 200), width = 9.0}
	if offset >= 0.0:
		avenue.lane_offset = offset
	l.roads.append(avenue)
	return l


func _end(g: LaneGraph, lane: int) -> Vector2:
	return g.lanes[lane].points[g.lanes[lane].points.size() - 1]


func _lanes_into(g: LaneGraph, centre: Vector2) -> Array[int]:
	var out: Array[int] = []
	for i in g.lanes.size():
		if _end(g, i).distance_to(centre) < 15.0:
			out.append(i)
	return out


func test_roads_crossing_through_meet_at_one_junction() -> void:
	var g := LaneGraph.from_layout(_crossing())
	assert_eq(g.lanes.size(), 8, "each road cut in two at the crossing, a lane each way")
	var into := _lanes_into(g, Vector2(100, 100))
	assert_eq(into.size(), 4)
	var junction := g.junction_of(into[0])
	for lane in into:
		assert_eq(g.junction_of(lane), junction, "lane %d joins the crossing's junction" % lane)
		assert_eq(g.next[lane].size(), 3, "lane %d can go straight, left or right" % lane)
	assert_almost_eq(g.junction_centre(junction), Vector2(100, 100), Vector2(0.01, 0.01))


func test_dead_end_turns_round_into_its_own_road() -> void:
	var g := LaneGraph.from_layout(_crossing())
	for i in g.lanes.size():
		var end := _end(g, i)
		var at_edge := end.x < 10.0 or end.x > 190.0 or end.y < 10.0 or end.y > 190.0
		if not at_edge:
			continue
		assert_eq(g.next[i].size(), 1, "lane %d at the map edge has one way on" % i)
		var back := g.next[i][0]
		assert_eq(g.lanes[back].piece, g.lanes[i].piece, "and it is the same piece of road")
		assert_almost_eq((g.lanes[back].dir as Vector2).dot(g.lanes[i].dir), -1.0, 0.01, "going back")
		var along := absf((end - Vector2(100, 100)).dot(g.lanes[i].dir))
		assert_almost_eq(along, 100.0 - LaneGraph.DEAD_END_ROOM, 0.01, "short of the edge, with room to turn")
	assert_true(g.is_strongly_connected())


func test_lane_offset_sets_how_far_lanes_sit_from_the_middle() -> void:
	var g := LaneGraph.from_layout(_crossing(1.25))
	for lane: Dictionary in g.lanes:
		var off := absf(lane.points[0].x - 100.0) if lane.road == 1 else absf(lane.points[0].y - 100.0)
		var want := 1.25 if lane.road == 1 else 14.0 / 4.0
		assert_almost_eq(off, want, 0.01, "road %d" % lane.road)
		assert_eq(lane.offset, want)


## Come Up's district: a 400 m grid of six roads, all edge to edge and crossing.
func test_a_grid_of_through_roads_is_strongly_connected() -> void:
	var l := EstateLayout.new()
	l.size = Vector2(400, 400)
	l.roads.append({from = Vector2(0, 200), to = Vector2(400, 200), width = 14.0})
	l.roads.append({from = Vector2(200, 0), to = Vector2(200, 400), width = 12.0})
	for at: float in [80.0, 320.0]:
		l.roads.append({from = Vector2(0, at), to = Vector2(400, at), width = 9.0, lane_offset = 1.25})
		l.roads.append({from = Vector2(at, 0), to = Vector2(at, 400), width = 9.0, lane_offset = 1.25})
	var g := LaneGraph.from_layout(l)
	assert_eq(g.lanes.size(), 6 * 4 * 2, "every road cut into four pieces by the three it crosses")
	assert_true(g.is_strongly_connected())
	var centres := {}
	for i in g.lanes.size():
		centres[g.junction_of(i)] = true
	assert_eq(centres.size(), 9 + 12, "nine crossings and twelve dead ends")
