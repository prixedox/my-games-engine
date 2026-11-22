class_name LaneGraph
extends RefCounted
## Right-hand traffic lanes. Each road is split into pieces wherever another road
## meets it; each piece carries one lane per direction, offset to the right of travel.
## Map convention: Vector2(x, z) with -Z north, so the right of direction f is
## Vector2(-f.y, f.x) and `f.cross(p - centre) > 0` means p is right of travel.

const POINT_SPACING := 10.0
const LINK_SLACK := 4.0
## Lanes stop this far short of a crossing road's edge so turns stay in their own lane.
const JUNCTION_GAP := 1.0
## Lane ends closer than this belong to the same junction.
const JUNCTION_RADIUS := 12.0

## {road: int, piece: int, points: PackedVector2Array, dir: Vector2, width: float}
var lanes: Array[Dictionary] = []
## Lanes a car may take after reaching the end of lane i.
var next: Array[PackedInt32Array] = []
## Junction id of each lane's end, and each junction's centre.
var _junction_of := PackedInt32Array()
var _junction_centres := PackedVector2Array()


static func right_of(dir: Vector2) -> Vector2:
	return Vector2(-dir.y, dir.x)


static func from_layout(layout: EstateLayout) -> LaneGraph:
	var g := LaneGraph.new()
	var piece := 0
	for i in layout.roads.size():
		var road: Dictionary = layout.roads[i]
		var cuts := _cuts_along(layout, i)
		var dir: Vector2 = (road.to - road.from).normalized()
		for k in range(1, cuts.size()):
			var a: Vector2 = road.from.lerp(road.to, cuts[k - 1])
			var b: Vector2 = road.from.lerp(road.to, cuts[k])
			a += dir * _crossing_half_width(layout, i, a)
			b -= dir * _crossing_half_width(layout, i, b)
			g._add_lane(i, piece, a, b, road.width)
			g._add_lane(i, piece, b, a, road.width)
			piece += 1
	g._link_ends()
	g._cluster_junctions()
	return g


## Parameters in [0, 1] along road i where it starts, ends, or another road's end meets it.
static func _cuts_along(layout: EstateLayout, i: int) -> PackedFloat32Array:
	var road: Dictionary = layout.roads[i]
	var length: float = road.from.distance_to(road.to)
	var rect := EstateLayout.segment_rect(road)
	var cuts := PackedFloat32Array([0.0, 1.0])
	for j in layout.roads.size():
		if j == i:
			continue
		for end: Vector2 in [layout.roads[j].from, layout.roads[j].to]:
			if rect.has_point(end):
				var t := clampf((end - road.from).dot(road.to - road.from) / (length * length), 0.0, 1.0)
				if t > 0.01 and t < 0.99 and not _has_close(cuts, t, 1.0 / length):
					cuts.append(t)
	cuts.sort()
	return cuts


## How far a lane end at `p` on road i must pull back to clear the road crossing there.
static func _crossing_half_width(layout: EstateLayout, i: int, p: Vector2) -> float:
	var pull := 0.0
	for j in layout.roads.size():
		if j != i and EstateLayout.segment_rect(layout.roads[j]).grow(0.5).has_point(p):
			pull = maxf(pull, layout.roads[j].width / 2.0 + JUNCTION_GAP)
	return pull


static func _has_close(values: PackedFloat32Array, t: float, eps: float) -> bool:
	for v in values:
		if absf(v - t) < eps:
			return true
	return false


func _add_lane(road: int, piece: int, a: Vector2, b: Vector2, width: float) -> void:
	var dir := (b - a).normalized()
	var offset := right_of(dir) * width / 4.0
	var count := maxi(1, ceili(a.distance_to(b) / POINT_SPACING))
	var pts := PackedVector2Array()
	for k in count + 1:
		pts.append(a.lerp(b, float(k) / count) + offset)
	lanes.append({road = road, piece = piece, points = pts, dir = dir, width = width})
	next.append(PackedInt32Array())


func _link_ends() -> void:
	for i in lanes.size():
		var end: Vector2 = lanes[i].points[lanes[i].points.size() - 1]
		for j in lanes.size():
			if lanes[j].piece == lanes[i].piece:
				continue
			var reach: float = maxf(lanes[i].width, lanes[j].width) + LINK_SLACK
			if end.distance_to(lanes[j].points[0]) <= reach and lanes[i].dir.dot(lanes[j].dir) > -0.5:
				next[i].append(j)


## The lane with a point closest to `p`.
func nearest_lane(p: Vector2) -> int:
	var best := 0
	var best_d := INF
	for i in lanes.size():
		for q: Vector2 in lanes[i].points:
			var d := q.distance_squared_to(p)
			if d < best_d:
				best = i
				best_d = d
	return best


func junction_of(lane: int) -> int:
	return _junction_of[lane]


func junction_centre(junction: int) -> Vector2:
	return _junction_centres[junction]


func _cluster_junctions() -> void:
	_junction_of.resize(lanes.size())
	_junction_of.fill(-1)
	var members: Array[PackedVector2Array] = []
	for i in lanes.size():
		var end: Vector2 = lanes[i].points[lanes[i].points.size() - 1]
		for k in members.size():
			if _mean(members[k]).distance_to(end) <= JUNCTION_RADIUS:
				_junction_of[i] = k
				members[k].append(end)
				break
		if _junction_of[i] < 0:
			_junction_of[i] = members.size()
			members.append(PackedVector2Array([end]))
	for m in members:
		_junction_centres.append(_mean(m))


static func _mean(pts: PackedVector2Array) -> Vector2:
	var sum := Vector2.ZERO
	for p in pts:
		sum += p
	return sum / pts.size()


## Lane ends, where cars slow down.
func junction_points() -> PackedVector2Array:
	var out := PackedVector2Array()
	for lane in lanes:
		out.append(lane.points[lane.points.size() - 1])
	return out


func is_strongly_connected() -> bool:
	if lanes.is_empty():
		return true
	var back: Array[PackedInt32Array] = []
	back.resize(lanes.size())
	for i in lanes.size():
		for j in next[i]:
			back[j].append(i)
	return _reaches_all(next) and _reaches_all(back)


func _reaches_all(adj: Array[PackedInt32Array]) -> bool:
	var seen := PackedByteArray()
	seen.resize(lanes.size())
	var stack: Array[int] = [0]
	seen[0] = 1
	var count := 1
	while not stack.is_empty():
		var n: int = stack.pop_back()
		for m in adj[n]:
			if not seen[m]:
				seen[m] = 1
				count += 1
				stack.append(m)
	return count == lanes.size()


## Lane points between `range` metres from `from`, at least `clear` metres from every
## position in `taken`, away from the lane ends where junctions are: [{at, yaw}], yaw
## facing along the lane.
func open_spots(from: Vector3, range: Vector2, taken: Array[Vector3], clear: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for info: Dictionary in lanes:
		var pts: PackedVector2Array = info.points
		for i in range(2, pts.size() - 2):
			var at := Vector3(pts[i].x, 0, pts[i].y)
			var d := Vector2(at.x - from.x, at.z - from.z).length()
			if d < range.x or d > range.y:
				continue
			var free := true
			for p in taken:
				if Vector2(p.x - at.x, p.z - at.z).length() < clear:
					free = false
					break
			if free:
				out.append({at = at, yaw = atan2(-info.dir.x, -info.dir.y)})
	return out
