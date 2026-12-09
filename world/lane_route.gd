class_name LaneRoute
extends RefCounted
## Shortest-distance route over a LaneGraph (Dijkstra, a lane costs its length).

## Added to a route's length when it heads away from its goal.
const HOPELESS := 10000.0


## Lanes from `from_lane` to the road piece passing closest to `to` (either
## direction on it), both ends included.
static func find(graph: LaneGraph, from_lane: int, to: Vector2) -> PackedInt32Array:
	var piece: int = graph.lanes[graph.nearest_lane(to)].piece
	var route := _search(graph, from_lane, func(lane: int) -> bool: return graph.lanes[lane].piece == piece)
	if route.is_empty():
		push_error("LaneRoute.find: no route from lane %d to road piece %d near %s; the lane graph is not strongly connected" % [from_lane, piece, to])
		return PackedInt32Array([from_lane])
	return route


## Lanes from `from_lane` on to `to_lane` itself, both ends included; a lane to itself goes all the
## way round. Empty after a push_error when `to_lane` cannot be reached.
static func find_lane(graph: LaneGraph, from_lane: int, to_lane: int) -> PackedInt32Array:
	var route := PackedInt32Array()
	if from_lane == to_lane:
		# Round from each next lane, keeping the shortest.
		for n in graph.next[from_lane]:
			var rest := _search(graph, n, func(lane: int) -> bool: return lane == to_lane)
			if not rest.is_empty() and (route.is_empty() or route_length(graph, rest) < route_length(graph, route.slice(1))):
				route = PackedInt32Array([from_lane]) + rest
	else:
		route = _search(graph, from_lane, func(lane: int) -> bool: return lane == to_lane)
	if route.is_empty():
		push_error("LaneRoute.find_lane: no route from lane %d to lane %d; the lane graph is not strongly connected" % [from_lane, to_lane])
	return route


## A closed round of lanes passing every point of `waypoints` in order and back to the first: the
## lanes to drive, starting with the one by the first point. A bus route.
static func loop(graph: LaneGraph, waypoints: PackedVector2Array) -> PackedInt32Array:
	if waypoints.size() < 2:
		push_error("LaneRoute.loop: needs two or more waypoints, got %d" % waypoints.size())
		return PackedInt32Array()
	var start := best_start(graph, waypoints[0], waypoints[1])
	var lanes := PackedInt32Array([start])
	for k in range(1, waypoints.size()):
		lanes += find(graph, lanes[lanes.size() - 1], waypoints[k]).slice(1)
	var closing := find_lane(graph, lanes[lanes.size() - 1], start)
	if closing.is_empty():
		return PackedInt32Array()
	# The closing route ends on the start lane, which the round already begins with.
	return lanes + closing.slice(1, closing.size() - 1)


## Dijkstra from `from_lane` until `is_goal` accepts a lane; the lanes there, or empty.
static func _search(graph: LaneGraph, from_lane: int, is_goal: Callable) -> PackedInt32Array:
	var goal := -1
	var dist := {from_lane: 0.0}
	var came_from := {from_lane: -1}
	var done := {}
	# A binary heap of [cost, lane]; a lane pushed again at a lower cost leaves a stale entry behind.
	var heap: Array = [[0.0, from_lane]]
	while not heap.is_empty():
		var top: Array = _pop(heap)
		var lane: int = top[1]
		if done.has(lane):
			continue
		done[lane] = true
		if is_goal.call(lane):
			goal = lane
			break
		for n in graph.next[lane]:
			var cost: float = dist[lane] + _length(graph, n)
			if not dist.has(n) or cost < dist[n]:
				dist[n] = cost
				came_from[n] = lane
				_push(heap, [cost, n])
	var route := PackedInt32Array()
	if goal < 0:
		return route
	var at := goal
	while at != -1:
		route.insert(0, at)
		at = came_from[at]
	return route


static func _push(heap: Array, item: Array) -> void:
	heap.append(item)
	var i := heap.size() - 1
	while i > 0:
		var parent := (i - 1) / 2
		if heap[parent][0] <= item[0]:
			break
		heap[i] = heap[parent]
		i = parent
	heap[i] = item


static func _pop(heap: Array) -> Array:
	var top: Array = heap[0]
	var last: Array = heap.pop_back()
	if heap.is_empty():
		return top
	var i := 0
	var n := heap.size()
	while true:
		var child := 2 * i + 1
		if child >= n:
			break
		if child + 1 < n and heap[child + 1][0] < heap[child][0]:
			child += 1
		if heap[child][0] >= last[0]:
			break
		heap[i] = heap[child]
		i = child
	heap[i] = last
	return top


## Of the lanes passing within `radius` of `near`, the one with the shortest route to `to`.
static func best_start(graph: LaneGraph, near: Vector2, to: Vector2, radius := 8.0) -> int:
	var best := graph.nearest_lane(near)
	var best_len := INF
	for i in graph.lanes_near(near, radius):
		var close := false
		for q: Vector2 in graph.lanes[i].points:
			if q.distance_to(near) <= radius:
				close = true
				break
		if close:
			var length := length_to(graph, find(graph, i, to), near, to)
			if length < best_len:
				best = i
				best_len = length
	return best


## Metres to drive along `route`; with `start`, the first lane only counts from there to its end.
## How far `route` drives from `start` to the point of its last lane nearest `to`. A
## one-lane route that would have to pass `to` going the other way first counts as
## hopeless, so a car never sets off away from its goal on the goal's own road.
static func length_to(graph: LaneGraph, route: PackedInt32Array, start: Vector2, to: Vector2) -> float:
	var pts: PackedVector2Array = graph.lanes[route[route.size() - 1]].points
	var a := pts[0]
	var b := pts[pts.size() - 1]
	var span := maxf(a.distance_squared_to(b), 0.0001)
	var t := clampf((to - a).dot(b - a) / span, 0.0, 1.0)
	var total := route_length(graph, route, start) - (1.0 - t) * sqrt(span)
	if route.size() == 1 and t < clampf((start - a).dot(b - a) / span, 0.0, 1.0):
		total += HOPELESS
	return total


static func route_length(graph: LaneGraph, route: PackedInt32Array, start := Vector2.INF) -> float:
	var total := 0.0
	for k in route.size():
		var pts: PackedVector2Array = graph.lanes[route[k]].points
		if k == 0 and start != Vector2.INF:
			total += start.distance_to(pts[pts.size() - 1])
		else:
			total += _length(graph, route[k])
	return total


static func _length(graph: LaneGraph, lane: int) -> float:
	var pts: PackedVector2Array = graph.lanes[lane].points
	return pts[0].distance_to(pts[pts.size() - 1])
