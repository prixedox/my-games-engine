class_name LaneGraph
extends RefCounted
## Right-hand traffic lanes. Each road is split into pieces wherever another road
## meets or crosses it; each piece carries one lane per direction, offset to the right of
## travel by the road's `lane_offset` (default a quarter of its width). A lane that ends with
## no road beyond turns back into its own reverse lane.
## Map convention: Vector2(x, z) with -Z north, so the right of direction f is
## Vector2(-f.y, f.x) and `f.cross(p - centre) > 0` means p is right of travel.

const POINT_SPACING := 10.0
const LINK_SLACK := 4.0
## Lanes stop this far short of a crossing road's edge so turns stay in their own lane.
const JUNCTION_GAP := 1.0
## Lane ends whose junction points (on the road's centre line, before pulling back) are
## closer than this belong to the same junction.
const JUNCTION_RADIUS := 12.0
## A lane ending with no road beyond stops this far short of the road's end, leaving room to turn.
const DEAD_END_ROOM := 6.0

## {road: int, piece: int, points: PackedVector2Array, dir: Vector2, width: float, offset: float}
var lanes: Array[Dictionary] = []
## Lanes a car may take after reaching the end of lane i.
var next: Array[PackedInt32Array] = []
## Junction id of each lane's end, and each junction's centre.
var _junction_of := PackedInt32Array()
var _junction_centres := PackedVector2Array()
## Where each lane starts and ends on its road's centre line, before pulling back from the junction.
var _start_nodes := PackedVector2Array()
var _end_nodes := PackedVector2Array()


static func right_of(dir: Vector2) -> Vector2:
	return Vector2(-dir.y, dir.x)


## The layout built from, for the height of a point (bridges included); null for a graph made by hand.
var layout: EstateLayout


## The height under `xz` (EstateLayout.height_at): 0 on a flat layout or a graph made by hand.
func height_at(xz: Vector2) -> float:
	return 0.0 if layout == null else layout.height_at(xz)


static func from_layout(layout: EstateLayout) -> LaneGraph:
	var g := LaneGraph.new()
	g.layout = layout
	var piece := 0
	for i in layout.roads.size():
		var road: Dictionary = layout.roads[i]
		var cuts := _cuts_along(layout, i)
		var dir: Vector2 = (road.to - road.from).normalized()
		for k in range(1, cuts.size()):
			var node_a: Vector2 = road.from.lerp(road.to, cuts[k - 1])
			var node_b: Vector2 = road.from.lerp(road.to, cuts[k])
			var a := node_a + dir * _pull_back(layout, i, node_a)
			var b := node_b - dir * _pull_back(layout, i, node_b)
			var offset: float = road.get("lane_offset", road.width / 4.0)
			g._add_lane(i, piece, a, b, road.width, offset, node_a, node_b)
			g._add_lane(i, piece, b, a, road.width, offset, node_b, node_a)
			piece += 1
	g._link_ends()
	g._link_dead_ends()
	g._cluster_junctions()
	return g


## Parameters in [0, 1] along road i where it starts, ends, another road's end meets it,
## or another road's centre line crosses it.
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
		var cross: Variant = Geometry2D.segment_intersects_segment(road.from, road.to, layout.roads[j].from, layout.roads[j].to)
		if cross != null:
			var t := (cross as Vector2).distance_to(road.from) / length
			if t > 0.01 and t < 0.99 and not _has_close(cuts, t, 1.0 / length):
				cuts.append(t)
	cuts.sort()
	return cuts


## How far a lane end at `p` on road i must pull back to clear the road crossing there,
## or to leave room to turn round where no road meets it.
static func _pull_back(layout: EstateLayout, i: int, p: Vector2) -> float:
	var pull := 0.0
	for j in layout.roads.size():
		if j != i and EstateLayout.segment_rect(layout.roads[j]).grow(0.5).has_point(p):
			pull = maxf(pull, layout.roads[j].width / 2.0 + JUNCTION_GAP)
	return pull if pull > 0.0 else DEAD_END_ROOM


static func _has_close(values: PackedFloat32Array, t: float, eps: float) -> bool:
	for v in values:
		if absf(v - t) < eps:
			return true
	return false


func _add_lane(road: int, piece: int, a: Vector2, b: Vector2, width: float, offset: float, start_node: Vector2, end_node: Vector2) -> void:
	var dir := (b - a).normalized()
	var count := maxi(1, ceili(a.distance_to(b) / POINT_SPACING))
	var pts := PackedVector2Array()
	for k in count + 1:
		pts.append(a.lerp(b, float(k) / count) + right_of(dir) * offset)
	lanes.append({road = road, piece = piece, points = pts, dir = dir, width = width, offset = offset})
	next.append(PackedInt32Array())
	_start_nodes.append(start_node)
	_end_nodes.append(end_node)


func _link_ends() -> void:
	for i in lanes.size():
		var end: Vector2 = lanes[i].points[lanes[i].points.size() - 1]
		for j in lanes.size():
			if lanes[j].piece == lanes[i].piece:
				continue
			var reach: float = maxf(lanes[i].width, lanes[j].width) + LINK_SLACK
			# Straight across a crossing road wider than this one is further than `reach`.
			var same_crossing := _end_nodes[i].distance_to(_start_nodes[j]) < 0.5
			var close := same_crossing or end.distance_to(lanes[j].points[0]) <= reach
			if close and lanes[i].dir.dot(lanes[j].dir) > -0.5:
				next[i].append(j)


## A lane leading nowhere turns round into the other lane of its own piece.
func _link_dead_ends() -> void:
	for i in lanes.size():
		if not next[i].is_empty():
			continue
		for j in lanes.size():
			if j != i and lanes[j].piece == lanes[i].piece:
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
		# Clustered by the centre-line point: the pulled-back lane ends of a wide crossing lie
		# further apart than the radius, on opposite sides of it.
		var end := _end_nodes[i]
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
