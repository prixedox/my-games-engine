class_name TrafficBrain
extends RefCounted
## Follows LaneGraph lanes: hands out a steering point ahead of the car and a
## target speed, and picks a random onward lane at each lane end.

const CRUISE := 9.0
const JUNCTION := 4.0
## Far enough out to brake from cruise to junction speed before the lane ends.
const SLOW_WITHIN := 20.0
## A lane point counts as passed once the car is this close or beyond it.
const PASS_RADIUS := 4.0

var graph: LaneGraph
var lane: int
## Cruise speed on open road; police drive faster than traffic.
var cruise := CRUISE
var junction_speed := JUNCTION

var _index := 1
var _rng := RandomNumberGenerator.new()
## Lanes still to drive, in order, before random turns resume.
var _route := PackedInt32Array()
## The lane taken at the end of this one, decided early so the car knows whether to slow.
var _next := -1
## A round driven again and again (a bus route); empty for random turns.
var _loop := PackedInt32Array()


func _init(lane_graph: LaneGraph, start_lane: int, seed: int) -> void:
	graph = lane_graph
	lane = start_lane
	_rng.seed = seed


func steer_point(pos: Vector2, lookahead: float) -> Vector2:
	_advance(pos)
	var pts: PackedVector2Array = graph.lanes[lane].points
	var i := _index
	while i < pts.size() - 1 and pts[i].distance_to(pos) < lookahead:
		i += 1
	return pts[i]


func target_speed(pos: Vector2) -> float:
	var pts: PackedVector2Array = graph.lanes[lane].points
	if pos.distance_to(pts[pts.size() - 1]) >= SLOW_WITHIN:
		return cruise
	var turn: float = (graph.lanes[lane].dir as Vector2).dot(graph.lanes[_upcoming()].dir)
	if turn > 0.99:
		return cruise
	if graph.ends_in_bend(lane):
		# Round a bend no slower than at a junction, slower the sharper it is.
		return lerpf(junction_speed, cruise, clampf((turn - 0.6) / 0.39, 0.0, 1.0))
	return junction_speed


## The lane after this one: the route's next lane, else a random pick made once.
func _upcoming() -> int:
	if _next < 0 and _route.is_empty() and not _loop.is_empty():
		_route = _round_from(lane)
	if _next < 0:
		var options: PackedInt32Array = graph.next[lane]
		if not _route.is_empty() and _route[0] in options:
			_next = _route[0]
		else:
			_next = options[_rng.randi() % options.size()]
	return _next


## Follow `lanes` (starting with the current lane) instead of turning at random.
func set_route(lanes: PackedInt32Array) -> void:
	_route = lanes.slice(1) if not lanes.is_empty() and lanes[0] == lane else lanes
	_next = -1


## Drive `lanes` round and round (LaneRoute.loop), from wherever the car is now.
func set_loop(lanes: PackedInt32Array) -> void:
	_loop = lanes
	_route = _round_from(lane)
	_next = -1


## The lanes after `from` on the loop, once round; off the loop, the way back onto it first.
func _round_from(from: int) -> PackedInt32Array:
	var k := _loop.find(from)
	if k >= 0:
		return _loop.slice(k + 1) + _loop.slice(0, k + 1)
	return LaneRoute.find_lane(graph, from, _loop[0]).slice(1) + _loop.slice(1) + _loop.slice(0, 1)


func _advance(pos: Vector2) -> void:
	var pts: PackedVector2Array = graph.lanes[lane].points
	var dir: Vector2 = graph.lanes[lane].dir
	while _index < pts.size() and (pts[_index].distance_to(pos) < PASS_RADIUS or (pts[_index] - pos).dot(dir) < 0.0):
		_index += 1
	if _index >= pts.size():
		var chosen := _upcoming()
		if not _route.is_empty() and _route[0] == chosen:
			_route = _route.slice(1)
		else:
			_route = PackedInt32Array()
		lane = chosen
		_next = -1
		# Aim at the new lane's first point too: skipping it cuts the corner of a turn into the
		# oncoming lane, which on a narrow street meets the car waiting at its stop line.
		_index = 0
