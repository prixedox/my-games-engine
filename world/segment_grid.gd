class_name SegmentGrid
extends RefCounted
## Segments ({from, to, width}) or points filed in square buckets, so "what is near here" never scans a
## whole city's roads. Queries return candidates (every item whose bounds, grown as filed, touch the
## query); callers still run their exact test on each.

const BUCKET := 32.0

var _cells: Dictionary = {}
var _bucket := BUCKET


## Segments filed by their footprint's bounds (EstateLayout.segment_rect) grown by `grow`.
static func of_segments(segs: Array, grow: float = 0.0, bucket: float = BUCKET) -> SegmentGrid:
	var g := SegmentGrid.new()
	g._bucket = bucket
	for i in segs.size():
		g._file(EstateLayout.segment_rect(segs[i], grow), i)
	return g


## Rects filed over every bucket they touch.
static func of_rects(rects: Array, bucket: float = BUCKET) -> SegmentGrid:
	var g := SegmentGrid.new()
	g._bucket = bucket
	for i in rects.size():
		g._file(rects[i], i)
	return g


## Points filed where they are.
static func of_points(points: PackedVector2Array, bucket: float = BUCKET) -> SegmentGrid:
	var g := SegmentGrid.new()
	g._bucket = bucket
	for i in points.size():
		g.add_point(points[i], i)
	return g


func add_point(p: Vector2, id: int) -> void:
	var key := Vector2i(floori(p.x / _bucket), floori(p.y / _bucket))
	# Packed arrays are values: append to the dictionary's own copy, then store it back.
	var ids: PackedInt32Array = _cells.get(key, PackedInt32Array())
	ids.append(id)
	_cells[key] = ids


func _file(r: Rect2, id: int) -> void:
	var lo := Vector2i(floori(r.position.x / _bucket), floori(r.position.y / _bucket))
	var hi := Vector2i(floori(r.end.x / _bucket), floori(r.end.y / _bucket))
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			var key := Vector2i(x, y)
			var ids: PackedInt32Array = _cells.get(key, PackedInt32Array())
			ids.append(id)
			_cells[key] = ids


## Ids filed in any bucket `r` touches, each once, in ascending order.
func near_rect(r: Rect2) -> PackedInt32Array:
	var lo := Vector2i(floori(r.position.x / _bucket), floori(r.position.y / _bucket))
	var hi := Vector2i(floori(r.end.x / _bucket), floori(r.end.y / _bucket))
	if lo == hi:
		return _cells.get(lo, PackedInt32Array())
	var seen := {}
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			for id in _cells.get(Vector2i(x, y), PackedInt32Array()):
				seen[id] = true
	var out := PackedInt32Array(seen.keys())
	out.sort()
	return out


## Ids filed in buckets within `radius` of `p`.
func near(p: Vector2, radius: float = 0.0) -> PackedInt32Array:
	return near_rect(Rect2(p, Vector2.ZERO).grow(radius))
