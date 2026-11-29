class_name WalkGraph
extends RefCounted
## Where pedestrians may walk: nodes along every pavement strip and footpath,
## joined along each strip, across short road crossings, and from paths to pavements.

const NODE_SPACING := 10.0
## Strip ends this close are joined: corners and crossings of a service road.
const CROSSING_REACH := 12.0
## Zebra crossings link a road's two pavements this often along it.
const ZEBRA_SPACING := 90.0
const ZEBRA_REACH := 13.0
## A footpath end joins the nearest pavement node within this distance.
const PATH_LINK_REACH := 12.0
const MAX_LINK := maxf(maxf(CROSSING_REACH, PATH_LINK_REACH), ZEBRA_REACH)

var points := PackedVector2Array()
var neighbours: Array[PackedInt32Array] = []


## The layout built from, for the height of a point (bridges included); null for a graph made by hand.
var layout: EstateLayout


## The height under `xz` (EstateLayout.height_at): 0 on a flat layout or a graph made by hand.
func height_at(xz: Vector2) -> float:
	return 0.0 if layout == null else layout.height_at(xz)


static func from_layout(layout: EstateLayout) -> WalkGraph:
	var g := WalkGraph.new()
	g.layout = layout
	var strip_ends: Array[int] = []
	var pavement_nodes := 0
	for i in layout.roads.size():
		var sides: Array[Array] = [[], []]
		for r in GroundBuilder.pavement_rects(layout, i):
			var line := _centre_line(r)
			var chain := g._add_chain(line[0], line[1])
			strip_ends.append(chain[0])
			strip_ends.append(chain[1])
			sides[g._side_of(layout.roads[i], r.get_center())].append_array(range(chain[0], chain[1] + 1))
		g._add_zebras(layout.roads[i], sides[0], sides[1])
	pavement_nodes = g.points.size()
	for a in strip_ends.size():
		for b in range(a + 1, strip_ends.size()):
			var i := strip_ends[a]
			var j := strip_ends[b]
			if i != j and g.points[i].distance_to(g.points[j]) <= CROSSING_REACH:
				g._link(i, j)
	for path: Dictionary in layout.paths:
		var chain := g._add_chain(path.from, path.to)
		for end in chain:
			var best := -1
			var best_d := PATH_LINK_REACH
			for k in pavement_nodes:
				var d := g.points[end].distance_to(g.points[k])
				if d <= best_d:
					best = k
					best_d = d
			if best >= 0:
				g._link(end, best)
	return g


## The long-axis centre line of a strip rect, as [from, to].
static func _centre_line(r: Rect2) -> Array[Vector2]:
	var c := r.get_center()
	if r.size.x >= r.size.y:
		return [Vector2(r.position.x, c.y), Vector2(r.end.x, c.y)]
	return [Vector2(c.x, r.position.y), Vector2(c.x, r.end.y)]


## Adds evenly spaced nodes from `a` to `b`, linked in a chain; returns [first, last].
func _add_chain(a: Vector2, b: Vector2) -> Array[int]:
	var count := maxi(1, ceili(a.distance_to(b) / NODE_SPACING))
	var first := points.size()
	for k in count + 1:
		points.append(a.lerp(b, float(k) / count))
		neighbours.append(PackedInt32Array())
		if k > 0:
			_link(first + k - 1, first + k)
	return [first, first + count]


## 0 or 1 for which side of `road` the point `p` lies on.
func _side_of(road: Dictionary, p: Vector2) -> int:
	var dir: Vector2 = road.to - road.from
	return 0 if dir.cross(p - road.from) < 0.0 else 1


## Crossings straight over the road, every ZEBRA_SPACING along it.
func _add_zebras(road: Dictionary, a: Array, b: Array) -> void:
	if a.is_empty() or b.is_empty():
		return
	var dir: Vector2 = (road.to - road.from).normalized()
	var length: float = road.from.distance_to(road.to)
	var d := ZEBRA_SPACING / 2.0
	while d < length:
		var at: Vector2 = road.from + dir * d
		var i := _closest_of(a, at)
		var j := _closest_of(b, points[i])
		if points[i].distance_to(points[j]) <= ZEBRA_REACH:
			_link(i, j)
		d += ZEBRA_SPACING


func _closest_of(ids: Array, p: Vector2) -> int:
	var best: int = ids[0]
	for k: int in ids:
		if points[k].distance_squared_to(p) < points[best].distance_squared_to(p):
			best = k
	return best


func _link(i: int, j: int) -> void:
	if not j in neighbours[i]:
		neighbours[i].append(j)
		neighbours[j].append(i)


func nearest(p: Vector2) -> int:
	var best := 0
	var best_d := INF
	for i in points.size():
		var d := points[i].distance_squared_to(p)
		if d < best_d:
			best = i
			best_d = d
	return best


func distance_to_edges(p: Vector2) -> float:
	var best := INF
	for i in points.size():
		for j in neighbours[i]:
			if j > i:
				var q := Geometry2D.get_closest_point_to_segment(p, points[i], points[j])
				best = minf(best, p.distance_to(q))
	return best


func components() -> Array[PackedInt32Array]:
	var seen := PackedByteArray()
	seen.resize(points.size())
	var out: Array[PackedInt32Array] = []
	for start in points.size():
		if seen[start]:
			continue
		var comp := PackedInt32Array()
		var stack: Array[int] = [start]
		seen[start] = 1
		while not stack.is_empty():
			var n: int = stack.pop_back()
			comp.append(n)
			for m in neighbours[n]:
				if not seen[m]:
					seen[m] = 1
					stack.append(m)
		out.append(comp)
	return out


## Node positions along the shortest walk from the node nearest `from` to the node nearest `to`.
func path(from: Vector2, to: Vector2) -> PackedVector2Array:
	var start := nearest(from)
	var goal := nearest(to)
	var dist := {start: 0.0}
	var came_from := {start: -1}
	var open: Array[int] = [start]
	while not open.is_empty():
		var best := 0
		for k in open.size():
			if dist[open[k]] < dist[open[best]]:
				best = k
		var n: int = open.pop_at(best)
		if n == goal:
			break
		for m in neighbours[n]:
			var cost: float = dist[n] + points[n].distance_to(points[m])
			if not dist.has(m) or cost < dist[m]:
				dist[m] = cost
				came_from[m] = n
				if not m in open:
					open.append(m)
	var out := PackedVector2Array()
	if not came_from.has(goal):
		return PackedVector2Array([points[start]])
	var at := goal
	while at != -1:
		out.insert(0, points[at])
		at = came_from[at]
	return out
