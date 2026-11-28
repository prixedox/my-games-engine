extends GutTest
## Traffic on a narrow street that ends at the map edge, with cars parked at the kerb.

const STREET_Z := 30.0
const OFFSET := 1.25
const PARKED_OFF := 3.3

var _graph: LaneGraph


func before_each() -> void:
	var l := EstateLayout.new()
	l.size = Vector2(300, 60)
	l.roads.append({from = Vector2(0, STREET_Z), to = Vector2(300, STREET_Z), width = 9.0, lane_offset = OFFSET})
	l.spawn = Vector3(5, 0, 5)
	add_child_autofree(WorldBuilder.build(l))
	_graph = LaneGraph.from_layout(l)


## The lane heading east (+X), towards the dead end at x = 300.
func _east_lane() -> int:
	for i in _graph.lanes.size():
		if (_graph.lanes[i].dir as Vector2).x > 0.5:
			return i
	return -1


func _car_at(x: float, z: float, yaw: float, seed: int) -> Car:
	var car := CarBuilder.build(&"hranatka", seed)
	add_child_autofree(car)
	car.global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(x, WorldBuilder.PARKED_DROP, z))
	return car


func _traffic(x: float) -> Car:
	var lane := _east_lane()
	var info: Dictionary = _graph.lanes[lane]
	var car := _car_at(x, info.points[0].y, atan2(-info.dir.x, -info.dir.y), 1)
	TrafficDriver.attach(car, _graph, lane, 1, JunctionLocks.new())
	return car


func test_turns_round_at_a_dead_end_on_a_street_narrower_than_its_turning_circle() -> void:
	var car := _traffic(240.0)
	var furthest := 0.0
	var widest := 0.0
	for half_second in 60:
		await wait_seconds(0.5)
		furthest = maxf(furthest, car.global_position.x)
		widest = maxf(widest, absf(car.global_position.z - STREET_Z))
	assert_lt(car.global_position.x, 250.0, "drove back west from the dead end")
	assert_lt((-car.global_basis.z).x, -0.9, "facing west")
	assert_lt(furthest, 300.0 - 1.0, "turned short of the map edge")
	assert_lt(widest, 4.5, "kept to the street (half width 4.5 m) while turning")
	assert_gt(car.damage.health, 95.0)


func test_drives_past_cars_parked_at_the_kerb_without_stopping() -> void:
	var car := _traffic(40.0)
	# Right-hand traffic: the kerb on the right of eastbound cars is at +Z.
	for x: float in [90.0, 120.0, 150.0]:
		_car_at(x, STREET_Z + PARKED_OFF, PI / 2.0, int(x))
	var slowest := INF
	for tick in 60 * 20:
		await wait_physics_frames(1)
		var x := car.global_position.x
		if x > 80.0 and x < 160.0:
			slowest = minf(slowest, car.forward_speed())
	assert_gt(car.global_position.x, 160.0, "got past the parked cars")
	assert_gt(slowest, 5.0, "never slowed for them")
	assert_gt(car.damage.health, 95.0)
