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
## Roads meeting at a slant shallower than this sine pull back as if it were this steep.
const MIN_CROSSING_SINE := 0.35

## {road: int, piece: int, points: PackedVector2Array, dir: Vector2, width: float, offset: float}
var lanes: Array[Dictionary] = []
## The lanes of each road piece: two, or one on a one-way road.
var pieces: Array[PackedInt32Array] = []
## Lanes a car may take after reaching the end of lane i.
var next: Array[PackedInt32Array] = []
## Junction id of each lane's end, and each junction's centre.
var _junction_of := PackedInt32Array()
var _junction_centres := PackedVector2Array()
## Where each lane starts and ends on its road's centre line, before pulling back from the junction.
var _start_nodes := PackedVector2Array()
## 1 where a lane ends at a bend (is_bend), not a junction.
var _end_bends := PackedByteArray()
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
			var bend_a := k == 1 and is_bend(layout, i, node_a)
			var bend_b := k == cuts.size() - 1 and is_bend(layout, i, node_b)
			var pull_a := 0.0 if bend_a else _pull_back(layout, i, node_a)
			var pull_b := 0.0 if bend_b else _pull_back(layout, i, node_b)
			# A short piece (a map's road is many) cannot pull back past itself: keep a lane on it.
			var room := node_a.distance_to(node_b) * MAX_PULL_SHARE
			if pull_a + pull_b > room:
				var scale := room / (pull_a + pull_b)
				pull_a *= scale
				pull_b *= scale
			var a := node_a + dir * pull_a
			var b := node_b - dir * pull_b
			var oneway: bool = road.get("oneway", false)
			var offset: float = road.get("lane_offset", 0.0 if oneway else road.width / 4.0)
			g.pieces.append(PackedInt32Array())
			g._add_lane(i, piece, a, b, road.width, offset, node_a, node_b, bend_b)
			if not oneway:
				g._add_lane(i, piece, b, a, road.width, offset, node_b, node_a, bend_a)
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
	var cuts := PackedFloat32Array([0.0, 1.0])
	for j in layout.grid(&"roads").near_rect(EstateLayout.segment_rect(road)):
		if j == i or not same_level(road, layout.roads[j]):
			continue
		for end: Vector2 in [layout.roads[j].from, layout.roads[j].to]:
			if EstateLayout.on_segment(road, end):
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
## or to leave room to turn round where no road meets it. A road crossing at a slant is wider
## along this one, by 1 / sin of the angle between them (capped at MIN_CROSSING_SINE), and a lane
## off the centre line meets its edge sooner on one side: the offset times cot of the angle more.
static func _pull_back(layout: EstateLayout, i: int, p: Vector2) -> float:
	var pull := 0.0
	var dir: Vector2 = (layout.roads[i].to - layout.roads[i].from).normalized()
	var offset: float = layout.roads[i].get("lane_offset", layout.roads[i].width / 4.0)
	for j in layout.near(&"roads", p, 0.5):
		var other: Dictionary = layout.roads[j]
		if j != i and same_level(layout.roads[i], other) and EstateLayout.on_segment(other, p, 0.5):
			var other_dir: Vector2 = (other.to - other.from).normalized()
			var sine := maxf(absf(dir.cross(other_dir)), MIN_CROSSING_SINE)
			var cosine := absf(dir.dot(other_dir))
			pull = maxf(pull, (other.width / 2.0 + JUNCTION_GAP + offset * cosine) / sine)
	return pull if pull > 0.0 else DEAD_END_ROOM


## Whether two roads meet where they cross: both on the same `layer` (default 0; a bridge is 1, a
## tunnel -1), so a flyover crossing a street is no junction.
static func same_level(a: Dictionary, b: Dictionary) -> bool:
	return a.get("layer", 0) == b.get("layer", 0)


## At most this share of a road piece goes to pulling its lanes back from the junctions at its ends.
const MAX_PULL_SHARE := 0.8
## The sharpest turn where two roads meeting end to end still count as one road bending.
const BEND_MAX_DEGREES := 50.0
## How close two centre lines' ends must be to meet.
const MEET := 0.5


## Whether road i's end at `p` only bends on into one other road: exactly one other centre line
## touches `p`, it ends there too, and the turn is gentler than BEND_MAX_DEGREES. A street drawn as
## a polyline (from a map) is a chain of segments; its bends are no junctions, so lanes run on
## through them without stopping, locking or pulling back.
static func is_bend(layout: EstateLayout, i: int, p: Vector2) -> bool:
	var road: Dictionary = layout.roads[i]
	var into: Vector2 = (road.to - road.from).normalized()
	if p.distance_to(road.from) < MEET:
		into = -into
	elif p.distance_to(road.to) >= MEET:
		return false
	var other := -1
	for j in layout.near(&"roads", p, MEET):
		if j == i:
			continue
		var r: Dictionary = layout.roads[j]
		if Geometry2D.get_closest_point_to_segment(p, r.from, r.to).distance_to(p) >= MEET:
			continue
		if other >= 0:
			return false
		other = j
	if other < 0:
		return false
	var o: Dictionary = layout.roads[other]
	var out: Vector2 = (o.to - o.from).normalized()
	if p.distance_to(o.to) < MEET:
		out = -out
	elif p.distance_to(o.from) >= MEET:
		return false
	return into.dot(out) > cos(deg_to_rad(BEND_MAX_DEGREES))


static func _has_close(values: PackedFloat32Array, t: float, eps: float) -> bool:
	for v in values:
		if absf(v - t) < eps:
			return true
	return false


func _add_lane(road: int, piece: int, a: Vector2, b: Vector2, width: float, offset: float, start_node: Vector2, end_node: Vector2, end_bend := false) -> void:
	_end_bends.append(1 if end_bend else 0)
	var dir := (b - a).normalized()
	var count := maxi(1, ceili(a.distance_to(b) / POINT_SPACING))
	var pts := PackedVector2Array()
	for k in count + 1:
		pts.append(a.lerp(b, float(k) / count) + right_of(dir) * offset)
	pieces[piece].append(lanes.size())
	lanes.append({road = road, piece = piece, points = pts, dir = dir, width = width, offset = offset})
	next.append(PackedInt32Array())
	_start_nodes.append(start_node)
	_end_nodes.append(end_node)


## How far a lane's start may lie from another lane's end node and still be linked to it: the
## widest pull-back (a road crossing at MIN_CROSSING_SINE) twice, plus the linking reach.
const LINK_SEARCH := 80.0


func _link_ends() -> void:
	var starts := SegmentGrid.of_points(_start_nodes, LINK_SEARCH)
	for i in lanes.size():
		var end: Vector2 = lanes[i].points[lanes[i].points.size() - 1]
		for j in starts.near(_end_nodes[i], LINK_SEARCH):
			if lanes[j].piece == lanes[i].piece:
				continue
			var reach: float = maxf(lanes[i].width, lanes[j].width) + LINK_SLACK
			# Straight across a crossing road wider than this one is further than `reach`.
			var same_crossing := _end_nodes[i].distance_to(_start_nodes[j]) < 0.5
			# Round a bend only onto the road it bends into.
			var close := same_crossing or (not _end_bends[i] and end.distance_to(lanes[j].points[0]) <= reach)
			if close and lanes[i].dir.dot(lanes[j].dir) > -0.5:
				next[i].append(j)


## A lane leading nowhere turns round into the other lane of its own piece; a one-way lane with
## nowhere to go (a carriageway cut off at the map's edge) joins the nearest lane starting near it.
func _link_dead_ends() -> void:
	for i in lanes.size():
		if not next[i].is_empty():
			continue
		for j in pieces[lanes[i].piece]:
			if j != i:
				next[i].append(j)
		if next[i].is_empty():
			var end: Vector2 = lanes[i].points[lanes[i].points.size() - 1]
			var best := -1
			var radius := SegmentGrid.BUCKET
			while best < 0 and radius < 1.0e5:
				for j in _points().near(end, radius):
					if j != i and lanes[j].piece != lanes[i].piece and (best < 0 or lanes[j].points[0].distance_to(end) < lanes[best].points[0].distance_to(end)):
						best = j
				radius *= 4.0
			if best >= 0:
				next[i].append(best)


var _point_grid: SegmentGrid


## Lanes filed by their points, POINT_SPACING apart, so a lane passing a spot has a point within
## half that of it.
func _points() -> SegmentGrid:
	if _point_grid == null:
		_point_grid = SegmentGrid.new()
		for i in lanes.size():
			for q: Vector2 in lanes[i].points:
				_point_grid.add_point(q, i)
	return _point_grid


## Lanes with a point within `radius` of `p`, each once.
func lanes_near(p: Vector2, radius: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in _points().near(p, radius):
		if out.has(i):
			continue
		for q: Vector2 in lanes[i].points:
			if q.distance_to(p) <= radius:
				out.append(i)
				break
	return out


## The lane with a point closest to `p`.
func nearest_lane(p: Vector2) -> int:
	var best := 0
	var radius := SegmentGrid.BUCKET
	while radius < 1.0e6 and not lanes.is_empty():
		var best_d := INF
		for i in _points().near(p, radius):
			for q: Vector2 in lanes[i].points:
				var d := q.distance_squared_to(p)
				if d < best_d:
					best = i
					best_d = d
		# Every point within `radius` is in the buckets searched; one further out may not be the closest.
		if best_d <= radius * radius:
			return best
		radius *= 4.0
	return best


## The junction lane `lane` ends at, or -1 where it ends at a bend.
func junction_of(lane: int) -> int:
	return _junction_of[lane]


func junction_centre(junction: int) -> Vector2:
	return _junction_centres[junction]


func _cluster_junctions() -> void:
	_junction_of.resize(lanes.size())
	_junction_of.fill(-1)
	var members: Array[PackedVector2Array] = []
	var found := SegmentGrid.of_points(PackedVector2Array(), 2.0 * JUNCTION_RADIUS)
	for i in lanes.size():
		if _end_bends[i]:
			continue
		# Clustered by the centre-line point: the pulled-back lane ends of a wide crossing lie
		# further apart than the radius, on opposite sides of it.
		var end := _end_nodes[i]
		# A junction's mean stays within JUNCTION_RADIUS of its first member, so only junctions
		# started within twice that can take this end.
		for k in found.near(end, 2.0 * JUNCTION_RADIUS):
			if _mean(members[k]).distance_to(end) <= JUNCTION_RADIUS:
				_junction_of[i] = k
				members[k].append(end)
				break
		if _junction_of[i] < 0:
			_junction_of[i] = members.size()
			found.add_point(end, members.size())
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
	for i in lanes.size():
		if not _end_bends[i]:
			out.append(lanes[i].points[lanes[i].points.size() - 1])
	return out


## Whether lane `lane` ends at a bend (is_bend): it runs straight on into the next, with no junction.
func ends_in_bend(lane: int) -> bool:
	return _end_bends[lane] == 1


## The strongly connected component of every lane (Kosaraju): lanes sharing one can each reach the other.
func components() -> PackedInt32Array:
	var n := lanes.size()
	var order := PackedInt32Array()
	var seen := PackedByteArray()
	seen.resize(n)
	for s in n:
		if seen[s]:
			continue
		seen[s] = 1
		var stack: Array[Vector2i] = [Vector2i(s, 0)]
		while not stack.is_empty():
			var top := stack[stack.size() - 1]
			if top.y < next[top.x].size():
				stack[stack.size() - 1] = Vector2i(top.x, top.y + 1)
				var w := next[top.x][top.y]
				if not seen[w]:
					seen[w] = 1
					stack.append(Vector2i(w, 0))
			else:
				order.append(top.x)
				stack.pop_back()
	var back: Array[PackedInt32Array] = []
	back.resize(n)
	for v in n:
		for w in next[v]:
			back[w].append(v)
	var comp := PackedInt32Array()
	comp.resize(n)
	comp.fill(-1)
	var count := 0
	for k in range(n - 1, -1, -1):
		var root := order[k]
		if comp[root] >= 0:
			continue
		comp[root] = count
		var todo: Array[int] = [root]
		while not todo.is_empty():
			var v: int = todo.pop_back()
			for w in back[v]:
				if comp[w] < 0:
					comp[w] = count
					todo.append(w)
		count += 1
	return comp


## Drops every lane outside the largest strongly connected component, so every lane left can reach
## every other: a map's odd one-way stub or cut-off service road keeps its paint but no traffic.
## Returns how many lanes went. Lane indices change.
func keep_largest_component() -> int:
	var comp := components()
	if comp.is_empty():
		return 0
	var sizes := {}
	for c in comp:
		sizes[c] = sizes.get(c, 0) + 1
	var big: int = sizes.keys().reduce(func(a: int, b: int) -> int: return a if sizes[a] >= sizes[b] else b)
	var remap := PackedInt32Array()
	remap.resize(lanes.size())
	remap.fill(-1)
	var kept := 0
	for i in lanes.size():
		if comp[i] == big:
			remap[i] = kept
			kept += 1
	var dropped := lanes.size() - kept
	if dropped == 0:
		return 0
	var new_lanes: Array[Dictionary] = []
	var new_next: Array[PackedInt32Array] = []
	var starts := PackedVector2Array()
	var ends := PackedVector2Array()
	var bends := PackedByteArray()
	var piece_map := {}
	var new_pieces: Array[PackedInt32Array] = []
	for i in lanes.size():
		if remap[i] < 0:
			continue
		var lane: Dictionary = lanes[i].duplicate()
		if not piece_map.has(lane.piece):
			piece_map[lane.piece] = new_pieces.size()
			new_pieces.append(PackedInt32Array())
		lane.piece = piece_map[lane.piece]
		new_pieces[lane.piece].append(new_lanes.size())
		new_lanes.append(lane)
		var onward := PackedInt32Array()
		for j in next[i]:
			if remap[j] >= 0:
				onward.append(remap[j])
		new_next.append(onward)
		starts.append(_start_nodes[i])
		ends.append(_end_nodes[i])
		bends.append(_end_bends[i])
	lanes = new_lanes
	next = new_next
	pieces = new_pieces
	_start_nodes = starts
	_end_nodes = ends
	_end_bends = bends
	_point_grid = null
	_junction_centres = PackedVector2Array()
	_cluster_junctions()
	return dropped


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
