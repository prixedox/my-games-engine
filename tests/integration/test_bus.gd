extends GutTest
## A bus drives a round of a block and waits at its stops.

const NORTH_Z := 30.0
const SOUTH_Z := 130.0
const WEST_X := 30.0
const EAST_X := 170.0
const WIDTH := 12.0

var _graph: LaneGraph


func before_each() -> void:
	var l := EstateLayout.new()
	l.size = Vector2(200, 160)
	for z in [NORTH_Z, SOUTH_Z]:
		l.roads.append({from = Vector2(0, z), to = Vector2(200, z), width = WIDTH})
	for x in [WEST_X, EAST_X]:
		l.roads.append({from = Vector2(x, 0), to = Vector2(x, 160), width = WIDTH})
	l.spawn = Vector3(100, 0, 80)
	add_child_autofree(WorldBuilder.build(l))
	_graph = LaneGraph.from_layout(l)


func _corners() -> PackedVector2Array:
	# Clockwise seen from above (+Y): east along the north road, south, west, north.
	return PackedVector2Array([Vector2(60, NORTH_Z), Vector2(EAST_X, 70), Vector2(120, SOUTH_Z), Vector2(WEST_X, 90)])


func test_a_round_through_waypoints_closes_on_itself() -> void:
	var lanes := LaneRoute.loop(_graph, _corners())
	assert_gte(lanes.size(), 4)
	for k in lanes.size():
		var after := lanes[(k + 1) % lanes.size()]
		assert_true(after in _graph.next[lanes[k]], "lane %d leads on to lane %d" % [lanes[k], after])


func test_a_lane_to_itself_goes_round() -> void:
	var start := _graph.nearest_lane(Vector2(60, NORTH_Z))
	var round_trip := LaneRoute.find_lane(_graph, start, start)
	assert_gt(round_trip.size(), 2)
	assert_eq(round_trip[0], start)
	assert_eq(round_trip[round_trip.size() - 1], start)


func test_bus_drives_its_round_and_waits_at_the_stop() -> void:
	var bus := CarBuilder.build(CarSpecs.BUS, 1)
	add_child_autofree(bus)
	# On the kerb to the right of the eastbound lane of the north road (right of +X is +Z).
	var stop := Vector2(110, NORTH_Z + WIDTH / 2.0 + 1.0)
	var driver := TrafficDriver.attach_bus(bus, _graph, _corners(), PackedVector2Array([stop]), 1, JunctionLocks.new())
	assert_not_null(driver)
	var start := Vector2(bus.global_position.x, bus.global_position.z)
	var reached := 0
	var waited_s := 0.0
	var left_start := false
	var back := false
	for tick in 60 * 120:
		await get_tree().physics_frame
		var at := Vector2(bus.global_position.x, bus.global_position.z)
		if reached < 4 and at.distance_to(_corners()[(reached + 1) % 4]) < 12.0:
			reached += 1
		if at.distance_to(stop) < 9.0 and absf(bus.forward_speed()) < 0.3:
			waited_s += 1.0 / 60.0
		left_start = left_start or at.distance_to(start) > 40.0
		if left_start and reached >= 4 and at.distance_to(start) < 15.0:
			back = true
			break
	assert_eq(reached, 4, "passed every waypoint in turn")
	assert_true(back, "came back round to where it set off")
	assert_gt(waited_s, TrafficDriver.STOP_WAIT_S - 1.0, "waited at the stop")
	assert_gt(bus.damage.health, 90.0, "kept off the kerbs")
