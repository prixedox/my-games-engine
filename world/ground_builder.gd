class_name GroundBuilder
extends RefCounted
## Grass, roads with raised pavements, footpaths, parking, paved areas, the tram bed
## and railway track.

const KERB_HEIGHT := 0.12
const PAVEMENT_WIDTH := 2.5
const SLAB_DEPTH := 0.1
## Visual-only surfaces sit a hair above the grass to avoid z-fighting.
const ROAD_TOP := 0.01
const PATH_TOP := 0.02
## Squares and yards lie between road and path height, so paths across them show.
const AREA_TOP := 0.015
const TRAM_BED := Vector2(3.0, 0.15)
const RAIL_GAUGE := 1.435
## Width and top of a railway's ballast bed.
const RAIL_BED := Vector2(3.4, 0.2)
## Footpaths are cut where they cross a road, to this precision.
const OFF_ROAD_STEP := 0.25
## With terrain, slabs bend to the ground's height at this spacing along their length.
const TERRAIN_PIECE := 4.0


static func build(layout: EstateLayout) -> Node3D:
	var ground := Node3D.new()
	ground.name = "Ground"
	var whole := Rect2(Vector2.ZERO, layout.size)
	# With terrain the ground is TerrainBuilder's chunks instead.
	if layout.terrain == null:
		_slab(ground, "Grass", whole, 0.0, 1.0, TexCache.material(&"grass", 0), Vector2(0.25, 0.25), true)
	var asphalt := TexCache.material(&"asphalt", 0)
	var pavement := TexCache.material(&"pavement", 0)
	Wetness.register(asphalt)
	Wetness.register(pavement)
	var slanted := SlabBatch.new()
	for i in layout.roads.size():
		var road: Dictionary = layout.roads[i]
		var surface: StringName = road.get("surface", &"asphalt")
		if EstateLayout.is_axis_aligned(road):
			if layout.terrain == null:
				_slab_on(layout, ground, "Road%d" % i, EstateLayout.segment_rect(road), ROAD_TOP, SLAB_DEPTH, surface_material(surface), surface_uv(surface), false)
			else:
				_on_mesh(layout, slanted, _rect_corners(EstateLayout.segment_rect(road)), ROAD_TOP, surface_material(surface), surface_uv(surface))
			var pieces := pavement_rects(layout, i)
			for j in pieces.size():
				if layout.terrain == null:
					_slab_on(layout, ground, "Pavement%d_%d" % [i, j], pieces[j], KERB_HEIGHT, SLAB_DEPTH, pavement, Vector2(0.5, 0.5), true)
				else:
					_slab_on_mesh(layout, slanted, _rect_corners(pieces[j]), KERB_HEIGHT, SLAB_DEPTH, pavement, Vector2(0.5, 0.5))
			continue
		var half: float = road.width / 2.0
		var u: Vector2 = (road.to - road.from).normalized()
		var surface_strip := {from = road.from - u * half, to = road.to + u * half, width = road.width}
		# On terrain the road lies on the mesh's own triangles, so a cross-slope never shows through it.
		if layout.terrain == null:
			_strip_on(layout, slanted, surface_strip, ROAD_TOP, SLAB_DEPTH, surface_material(surface), surface_uv(surface), false)
		else:
			_on_mesh(layout, slanted, _box_corners(surface_strip), ROAD_TOP, surface_material(surface), surface_uv(surface))
		for strip in pavement_strips(layout, i):
			if layout.terrain == null:
				_strip_on(layout, slanted, strip, KERB_HEIGHT, SLAB_DEPTH, pavement, Vector2(0.5, 0.5), true)
			else:
				_slab_on_mesh(layout, slanted, _box_corners(strip), KERB_HEIGHT, SLAB_DEPTH, pavement, Vector2(0.5, 0.5))
	for i in layout.paths.size():
		var path: Dictionary = layout.paths[i]
		var pieces := off_road(layout, path)
		if pieces.size() == 1 and pieces[0].from.is_equal_approx(_with_ends(path).from) and pieces[0].to.is_equal_approx(_with_ends(path).to) and EstateLayout.is_axis_aligned(path):
			_slab_on(layout, ground, "Path%d" % i, EstateLayout.segment_rect(path), PATH_TOP, SLAB_DEPTH, pavement, Vector2(0.5, 0.5), false)
			continue
		for piece in pieces:
			_strip_on(layout, slanted, piece, PATH_TOP, SLAB_DEPTH, pavement, Vector2(0.5, 0.5), false)
	for i in layout.parking.size():
		_slab_on(layout, ground, "Parking%d" % i, layout.parking[i], ROAD_TOP, SLAB_DEPTH, asphalt, Vector2(0.25, 0.25), false)
	for i in layout.areas.size():
		var area: Dictionary = layout.areas[i]
		if area.has("points"):
			_shaped_area(layout, slanted, area)
		else:
			_slab_on(layout, ground, "Area%d" % i, area.rect, AREA_TOP, SLAB_DEPTH, surface_material(area.surface), surface_uv(area.surface), false)
	if not layout.tram_track.is_empty():
		_tram(ground, layout.tram_track)
	for i in layout.rails.size():
		if EstateLayout.is_axis_aligned(layout.rails[i]):
			_railway(ground, "Railway%d" % i, layout.rails[i])
		else:
			_slanted_railway(layout, slanted, layout.rails[i])
	slanted.build(ground, "Slanted")
	ground.add_child(RoadMarkings.build(layout))
	return ground


static var _surfaces: Dictionary = {}


## The shared material of a road or area `surface` (one of EstateLayout.SURFACES).
static func surface_material(surface: StringName) -> StandardMaterial3D:
	if not _surfaces.has(surface):
		match surface:
			&"cobble": _surfaces[surface] = TexCache.material(&"cobbles", 0)
			&"concrete": _surfaces[surface] = TexCache.material(&"concrete", 5)
			&"gravel": _surfaces[surface] = TexCache.material(&"gravel", 0)
			_: _surfaces[surface] = TexCache.material(&"asphalt", 0)
	# Every call, as the wet list is cleared when a new game builds its city.
	if surface != &"gravel":
		Wetness.register(_surfaces[surface])
	return _surfaces[surface]


## What a foot at `pos` lands on, for its sound: &"asphalt", &"pavement" (slabs, setts,
## concrete, and anything raised such as stairs or platforms) or &"grass" (and gravel).
static func footing(layout: EstateLayout, pos: Vector3) -> StringName:
	if pos.y > KERB_HEIGHT + 0.3:
		return &"pavement"
	var at := Vector2(pos.x, pos.z)
	var near := layout.near(&"roads", at, PAVEMENT_WIDTH)
	for r in near:
		if EstateLayout.on_segment(layout.roads[r], at):
			return _footing_of(layout.roads[r].get("surface", &"asphalt"))
	# Pavements after every carriageway: at a junction one road's kerb strip covers the other's road.
	for r in near:
		if verge_width(layout.roads[r]) > 0.0 and EstateLayout.on_segment(layout.roads[r], at, verge_width(layout.roads[r])):
			return &"pavement"
	for lot: Rect2 in layout.parking:
		if lot.has_point(at):
			return &"asphalt"
	for p in layout.near(&"paths", at):
		if EstateLayout.on_segment(layout.paths[p], at):
			return &"pavement"
	for area: Dictionary in layout.areas:
		if EstateLayout.in_area(area, at):
			return _footing_of(area.surface)
	return &"grass"


static func _footing_of(surface: StringName) -> StringName:
	match surface:
		&"asphalt": return &"asphalt"
		&"gravel": return &"grass"
	return &"pavement"


## Texture repeats per metre, so setts and pebbles come out at their real size.
static func surface_uv(surface: StringName) -> Vector2:
	match surface:
		&"cobble": return Vector2(0.7, 0.7)
		&"gravel": return Vector2(0.4, 0.4)
	return Vector2(0.25, 0.25)


## The pavement strips on both sides of road `i`, cut where other roads cross them.
## Strips along Z also stop short of crossing roads' pavements so corners never overlap.
## How wide the raised pavement either side of `road` is: none for a road with a grass verge
## (`verge: &"grass"`, a country road).
static func verge_width(road: Dictionary) -> float:
	return 0.0 if road.get("verge", &"pavement") == &"grass" else PAVEMENT_WIDTH


## Only for a road along X or Z; pavement_strips covers every road.
static func pavement_rects(layout: EstateLayout, i: int) -> Array[Rect2]:
	var road: Dictionary = layout.roads[i]
	if verge_width(road) == 0.0:
		return []
	assert(EstateLayout.is_axis_aligned(road), "pavement_rects: road %d is slanted, use pavement_strips" % i)
	var along_x: bool = absf(road.to.x - road.from.x) >= absf(road.to.y - road.from.y)
	var core := EstateLayout.segment_rect(road)
	var strips: Array[Rect2] = []
	if along_x:
		strips.append(Rect2(core.position.x, core.position.y - PAVEMENT_WIDTH, core.size.x, PAVEMENT_WIDTH))
		strips.append(Rect2(core.position.x, core.end.y, core.size.x, PAVEMENT_WIDTH))
	else:
		strips.append(Rect2(core.position.x - PAVEMENT_WIDTH, core.position.y, PAVEMENT_WIDTH, core.size.y))
		strips.append(Rect2(core.end.x, core.position.y, PAVEMENT_WIDTH, core.size.y))
	var out: Array[Rect2] = []
	for strip in strips:
		var pieces: Array[Rect2] = [strip]
		for k in layout.grid(&"roads").near_rect(strip.grow(PAVEMENT_WIDTH)):
			if k == i or not LaneGraph.same_level(road, layout.roads[k]):
				continue
			var grow := 0.0 if along_x else verge_width(layout.roads[k])
			var cut := EstateLayout.segment_rect(layout.roads[k], grow)
			if not EstateLayout.is_axis_aligned(layout.roads[k]):
				# A slanted road cuts the strip only where its own footprint crosses it.
				var span := _cut_span(_rect_corners(strip), EstateLayout.segment_corners(layout.roads[k], grow), Vector2.ZERO, Vector2.RIGHT if along_x else Vector2.DOWN)
				if span.x >= span.y:
					continue
				cut = Rect2(span.x, strip.position.y, span.y - span.x, strip.size.y) if along_x else Rect2(strip.position.x, span.x, strip.size.x, span.y - span.x)
			var next: Array[Rect2] = []
			for p in pieces:
				next.append_array(_subtract_along(p, cut, along_x))
			pieces = next
		# A map's buildings stand right at the kerb: the pavement gives way to them.
		for o in layout.grid(&"outlines").near_rect(strip) if not layout.outlines.is_empty() else PackedInt32Array():
			var span := _cut_span(_rect_corners(strip), layout.outlines[o].points, Vector2.ZERO, Vector2.RIGHT if along_x else Vector2.DOWN)
			if span.x >= span.y:
				continue
			var cut := Rect2(span.x, strip.position.y, span.y - span.x, strip.size.y) if along_x else Rect2(strip.position.x, span.x, strip.size.x, span.y - span.x)
			var next: Array[Rect2] = []
			for p in pieces:
				next.append_array(_subtract_along(p, cut, along_x))
			pieces = next
		out.append_array(pieces)
	return out


## The pavement strips either side of road `i` as segments {from, to, width} along their centre
## lines, cut where other roads cross them (as pavement_rects, at any angle).
static func pavement_strips(layout: EstateLayout, i: int) -> Array[Dictionary]:
	var road: Dictionary = layout.roads[i]
	var out: Array[Dictionary] = []
	if verge_width(road) == 0.0:
		return out
	if EstateLayout.is_axis_aligned(road):
		var road_along_x: bool = absf(road.to.x - road.from.x) >= absf(road.to.y - road.from.y)
		for r in pavement_rects(layout, i):
			var c := r.get_center()
			if road_along_x:
				out.append({from = Vector2(r.position.x, c.y), to = Vector2(r.end.x, c.y), width = r.size.y})
			else:
				out.append({from = Vector2(c.x, r.position.y), to = Vector2(c.x, r.end.y), width = r.size.x})
		return out
	var along_x: bool = absf(road.to.x - road.from.x) >= absf(road.to.y - road.from.y)
	var u: Vector2 = (road.to - road.from).normalized()
	var half: float = road.width / 2.0
	var length: float = road.from.distance_to(road.to) + 2.0 * half
	for side: float in [-1.0, 1.0]:
		var start: Vector2 = road.from - u * half + LaneGraph.right_of(u) * side * (half + PAVEMENT_WIDTH / 2.0)
		var strip := {from = start, to = start + u * length, width = PAVEMENT_WIDTH}
		var corners := _box_corners(strip)
		var pieces: Array[Vector2] = [Vector2(0.0, length)]
		var cuts: Array[PackedVector2Array] = []
		for k in layout.grid(&"roads").near_rect(EstateLayout.segment_rect(strip, PAVEMENT_WIDTH)):
			if k == i or not LaneGraph.same_level(road, layout.roads[k]):
				continue
			var grow := 0.0 if along_x else verge_width(layout.roads[k])
			cuts.append(EstateLayout.segment_corners(layout.roads[k], grow))
		# A map's buildings stand right at the kerb: the pavement gives way to them.
		if not layout.outlines.is_empty():
			for o in layout.grid(&"outlines").near_rect(EstateLayout.segment_rect(strip)):
				cuts.append(layout.outlines[o].points)
		for cut in cuts:
			var span := _cut_span(corners, cut, start, u)
			if span.x >= span.y:
				continue
			var next: Array[Vector2] = []
			for p in pieces:
				if span.x > p.x:
					next.append(Vector2(p.x, minf(span.x, p.y)))
				if span.y < p.y:
					next.append(Vector2(maxf(span.y, p.x), p.y))
			pieces = next.filter(func(p: Vector2) -> bool: return p.y - p.x > 0.05)
		for p in pieces:
			out.append({from = start + u * p.x, to = start + u * p.y, width = PAVEMENT_WIDTH})
	return out


## Metres along `u` from `origin` that the overlap of convex `strip` and convex `cut` spans,
## or (INF, -INF) when they do not overlap.
static func _cut_span(strip: PackedVector2Array, cut: PackedVector2Array, origin: Vector2, u: Vector2) -> Vector2:
	var span := Vector2(INF, -INF)
	for poly: PackedVector2Array in Geometry2D.intersect_polygons(strip, cut):
		for p in poly:
			var t := (p - origin).dot(u)
			span = Vector2(minf(span.x, t), maxf(span.y, t))
	return span


static func _rect_corners(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


## A segment's box from end to end (not reaching past them, unlike EstateLayout.segment_corners).
static func _box_corners(seg: Dictionary) -> PackedVector2Array:
	var u: Vector2 = (seg.to - seg.from).normalized()
	var side := LaneGraph.right_of(u) * float(seg.width) / 2.0
	return PackedVector2Array([seg.from - side, seg.to - side, seg.to + side, seg.from + side])


## `seg` lengthened by half its width at each end: the footprint EstateLayout.on_segment tests.
## The pieces of `path` off every road, as strips end to end: a footpath crossing a road leaves the
## road's surface showing. A piece keeps the path's square end (half its width on) only where the path
## itself ends, not where a road cuts it.
static func off_road(layout: EstateLayout, path: Dictionary) -> Array[Dictionary]:
	var along: Vector2 = path.to - path.from
	var length := along.length()
	var u := along / length
	var steps := maxi(1, ceili(length / OFF_ROAD_STEP))
	# Only roads whose footprint (square ends included, so within half a width times √2 of its centre
	# line) the path's centre line comes near: most paths cross none and stay whole.
	var roads := PackedInt32Array()
	for r in layout.near(&"roads", (path.from + path.to) / 2.0, length / 2.0 + 1.0):
		var road: Dictionary = layout.roads[r]
		var pts := Geometry2D.get_closest_points_between_segments(path.from, path.to, road.from, road.to)
		if pts[0].distance_to(pts[1]) < float(road.width) * 0.75:
			roads.append(r)
	if roads.is_empty():
		return [_with_ends(path)]
	# Runs of samples off every road, as [first, last] sample.
	var runs: Array[Vector2i] = []
	for k in steps + 1:
		var p: Vector2 = path.from + u * (length * k / steps)
		var on := false
		for r in roads:
			if EstateLayout.on_segment(layout.roads[r], p):
				on = true
				break
		if on:
			continue
		if not runs.is_empty() and runs[-1].y == k - 1:
			runs[-1].y = k
		else:
			runs.append(Vector2i(k, k))
	var pieces: Array[Dictionary] = []
	for run in runs:
		var from: float = length * run.x / steps - (path.width / 2.0 if run.x == 0 else 0.0)
		var to: float = length * run.y / steps + (path.width / 2.0 if run.y == steps else 0.0)
		if to - from >= OFF_ROAD_STEP:
			pieces.append({from = path.from + u * from, to = path.from + u * to, width = path.width})
	return pieces


static func _with_ends(seg: Dictionary) -> Dictionary:
	var u: Vector2 = (seg.to - seg.from).normalized()
	return {from = seg.from - u * seg.width / 2.0, to = seg.to + u * seg.width / 2.0, width = seg.width}


## A slab under a slanted strip `seg` ({from, to, width}, end to end) with its top `top` above the
## ground, into `batch`: following the ground's height in TERRAIN_PIECE steps unless `follow` is off
## (then level at `top`). Colliding slabs get kerb faces and collide on top and at the kerbs.
## `local_uv` lays the texture along the strip (U along, V across) instead of in world X and Z.
static func _strip_on(layout: EstateLayout, batch: SlabBatch, seg: Dictionary, top: float, depth: float, mat: Material, uvpm: Vector2, collide: bool, local_uv := false, follow := true, sides := false) -> void:
	var from: Vector2 = seg.from
	var to: Vector2 = seg.to
	var length := from.distance_to(to)
	if length < 0.01:
		return
	var u := (to - from) / length
	var right := LaneGraph.right_of(u) * float(seg.width) / 2.0
	var steps := maxi(ceili(length / TERRAIN_PIECE), 1) if follow and layout.terrain != null else 1
	var key := SlabBatch.chunk_of((from + to) / 2.0)
	var height := func(p: Vector2) -> float: return (layout.height_at(p) if follow else 0.0) + top
	var down := Vector3(0, depth, 0)
	var out := Vector3(right.x, 0, right.y).normalized()
	for k in steps:
		var a := from + u * (length * k / steps)
		var b := from + u * (length * (k + 1) / steps)
		var ya: float = height.call(a)
		var yb: float = height.call(b)
		var ta := length * k / steps
		var tb := length * (k + 1) / steps
		var c: Array[Vector3] = [Vector3(a.x - right.x, ya, a.y - right.y), Vector3(b.x - right.x, yb, b.y - right.y), Vector3(b.x + right.x, yb, b.y + right.y), Vector3(a.x + right.x, ya, a.y + right.y)]
		var uv: Array[Vector2] = []
		if local_uv:
			uv = [Vector2(ta, 0.0) * uvpm, Vector2(tb, 0.0) * uvpm, Vector2(tb, seg.width) * uvpm, Vector2(ta, seg.width) * uvpm]
		else:
			for p in c:
				uv.append(Vector2(p.x, p.z) * uvpm)
		batch.add_quad(key, mat, c, uv, Vector3.UP, collide)
		if collide or sides:
			batch.add_quad(key, mat, [c[3], c[2], c[2] - down, c[3] - down], _side_uv(ta, tb, depth, uvpm), out, collide)
			batch.add_quad(key, mat, [c[1], c[0], c[0] - down, c[1] - down], _side_uv(ta, tb, depth, uvpm), -out, collide)
			if k == 0:
				batch.add_quad(key, mat, [c[0], c[3], c[3] - down, c[0] - down], _side_uv(0.0, seg.width, depth, uvpm), Vector3(-u.x, 0, -u.y), collide)
			if k == steps - 1:
				batch.add_quad(key, mat, [c[2], c[1], c[1] - down, c[2] - down], _side_uv(0.0, seg.width, depth, uvpm), Vector3(u.x, 0, u.y), collide)


## A paved area shaped by its `points`: flat triangles AREA_TOP over the ground, no collision, as rect
## areas. On terrain it is cut along the near mesh's squares and their diagonals, each corner on the
## mesh (TerrainShape.mesh_height_at), so every piece lies flat on one of the mesh's triangles.
static func _shaped_area(layout: EstateLayout, batch: SlabBatch, area: Dictionary) -> void:
	_on_mesh(layout, batch, area.points, AREA_TOP, surface_material(area.surface), surface_uv(area.surface))


## The polygon `pts` as a flat surface `top` over the ground, no collision, its texture in world X and
## Z. On terrain it is cut along the near mesh's squares and their diagonals, each corner on the mesh
## (EstateLayout.drawn_height_at), so every piece lies flat on one of the mesh's triangles.
static func _on_mesh(layout: EstateLayout, batch: SlabBatch, pts: PackedVector2Array, top: float, mat: Material, uvpm: Vector2, collide := false) -> void:
	var tris := Geometry2D.triangulate_polygon(pts)
	for t in range(0, tris.size(), 3):
		var tri := PackedVector2Array([pts[tris[t]], pts[tris[t + 1]], pts[tris[t + 2]]])
		# On terrain, cut along its grid, so a big square follows the slope instead of sinking under it.
		var pieces: Array[PackedVector2Array] = [tri] if layout.terrain == null else _on_grid(tri, TerrainShape.GRID)
		for piece: PackedVector2Array in pieces:
			for k in range(1, piece.size() - 1):
				var c: Array[Vector3] = []
				var uv: Array[Vector2] = []
				for p: Vector2 in [piece[0], piece[k], piece[k + 1]]:
					c.append(Vector3(p.x, layout.drawn_height_at(p) + top, p.y))
					uv.append(p * uvpm)
				var middle: Vector2 = (piece[0] + piece[k] + piece[k + 1]) / 3.0
				batch.add_triangle(SlabBatch.chunk_of(middle), mat, c, uv, Vector3.UP, collide)


## A raised slab on the mesh: the box `corners` (as _box_corners winds them) topped `top` over the
## drawn ground (_on_mesh), with faces `depth` deep round its edges, split where an edge crosses the
## mesh's edges so they meet the top without a slit. Top and faces collide.
static func _slab_on_mesh(layout: EstateLayout, batch: SlabBatch, corners: PackedVector2Array, top: float, depth: float, mat: Material, uvpm: Vector2) -> void:
	_on_mesh(layout, batch, corners, top, mat, uvpm, true)
	var down := Vector3(0, depth, 0)
	for i in corners.size():
		var p := corners[i]
		var q := corners[(i + 1) % corners.size()]
		var along := q - p
		var length := along.length()
		if length < 0.01:
			continue
		var out := Vector2(along.y, -along.x) / length
		var breaks := _mesh_breaks(p, q)
		for k in breaks.size() - 1:
			var a := p + along * breaks[k]
			var b := p + along * breaks[k + 1]
			if a.distance_to(b) < 0.001:
				continue
			var ta := Vector3(a.x, layout.drawn_height_at(a) + top, a.y)
			var tb := Vector3(b.x, layout.drawn_height_at(b) + top, b.y)
			batch.add_quad(SlabBatch.chunk_of((a + b) / 2.0), mat, [tb, ta, ta - down, tb - down], _side_uv(length * breaks[k], length * breaks[k + 1], depth, uvpm), Vector3(out.x, 0, out.y), true)


## Where along `a` to `b` (0 to 1, both ends included, in order) it crosses an edge of the near
## terrain mesh: a grid line or a square's diagonal from -X -Z to +X +Z.
static func _mesh_breaks(a: Vector2, b: Vector2) -> PackedFloat32Array:
	var ts := [0.0, 1.0]
	var d := b - a
	# Grid lines x = k GRID and z = k GRID, and diagonals x - z = k GRID.
	for line: Vector2 in [Vector2(a.x, d.x), Vector2(a.y, d.y), Vector2(a.x - a.y, d.x - d.y)]:
		if absf(line.y) < 0.000001:
			continue
		var lo := minf(line.x, line.x + line.y)
		var hi := maxf(line.x, line.x + line.y)
		for k in range(ceili(lo / TerrainShape.GRID), floori(hi / TerrainShape.GRID) + 1):
			var t := (k * TerrainShape.GRID - line.x) / line.y
			if t > 0.0 and t < 1.0:
				ts.append(t)
	ts.sort()
	return PackedFloat32Array(ts)


## The convex `tri` cut into the pieces it covers of a grid `step` wide, each square split along its
## diagonal from -X -Z to +X +Z as the terrain mesh is (each piece convex, wound as `tri`).
static func _on_grid(tri: PackedVector2Array, step: float) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	# Columns between lines x = k step, rows between z = k step, then each square's diagonal x - z = k step.
	for column in _cut_along(tri, Vector2(1, 0), step):
		for square in _cut_along(column, Vector2(0, 1), step):
			for piece in _cut_along(square, Vector2(1, -1), step):
				if piece.size() >= 3:
					out.append(piece)
	return out


## Convex `poly` cut along every line p · `axis` = k `step` that crosses it, as convex pieces wound as
## `poly` is, in order along `axis`.
static func _cut_along(poly: PackedVector2Array, axis: Vector2, step: float) -> Array[PackedVector2Array]:
	var lo := INF
	var hi := -INF
	for p in poly:
		var v := p.dot(axis)
		lo = minf(lo, v)
		hi = maxf(hi, v)
	var out: Array[PackedVector2Array] = []
	var rest := poly
	for k in range(floori(lo / step) + 1, ceili(hi / step)):
		var halves := _split(rest, axis, k * step)
		if halves[0].size() >= 3:
			out.append(halves[0])
		rest = halves[1]
	if rest.size() >= 3:
		out.append(rest)
	return out


## Convex `poly` split by the line p · `axis` = `at`: [the part below, the part above], each wound as
## `poly` is (either may be empty).
static func _split(poly: PackedVector2Array, axis: Vector2, at: float) -> Array[PackedVector2Array]:
	var below := PackedVector2Array()
	var above := PackedVector2Array()
	var n := poly.size()
	for i in n:
		var p := poly[i]
		var q := poly[(i + 1) % n]
		var vp := p.dot(axis) - at
		var vq := q.dot(axis) - at
		if vp <= 0.0:
			below.append(p)
		if vp >= 0.0:
			above.append(p)
		if (vp < 0.0 and vq > 0.0) or (vp > 0.0 and vq < 0.0):
			var cut := p.lerp(q, vp / (vp - vq))
			below.append(cut)
			above.append(cut)
	return [below, above]


static func _side_uv(t0: float, t1: float, depth: float, uvpm: Vector2) -> Array[Vector2]:
	return [Vector2(t0, 0.0) * uvpm, Vector2(t1, 0.0) * uvpm, Vector2(t1, depth) * uvpm, Vector2(t0, depth) * uvpm]


## `r` minus `cut`, splitting only along the strip's long axis.
static func _subtract_along(r: Rect2, cut: Rect2, along_x: bool) -> Array[Rect2]:
	if not r.intersects(cut):
		return [r]
	var out: Array[Rect2] = []
	if along_x:
		if cut.position.x > r.position.x:
			out.append(Rect2(r.position.x, r.position.y, cut.position.x - r.position.x, r.size.y))
		if cut.end.x < r.end.x:
			out.append(Rect2(cut.end.x, r.position.y, r.end.x - cut.end.x, r.size.y))
	else:
		if cut.position.y > r.position.y:
			out.append(Rect2(r.position.x, r.position.y, r.size.x, cut.position.y - r.position.y))
		if cut.end.y < r.end.y:
			out.append(Rect2(r.position.x, cut.end.y, r.size.x, r.end.y - cut.end.y))
	return out.filter(func(p: Rect2) -> bool: return p.size.x > 0.05 and p.size.y > 0.05)


## On a flat layout a flat slab (see _slab); with terrain the slab follows the ground's height along
## its long side in TERRAIN_PIECE steps: a draped top for the eye and, when it collides, a tilted box
## per step. Across its short side it stays level, as roads, pavements and lots are.
static func _slab_on(layout: EstateLayout, parent: Node3D, name: String, rect: Rect2, top: float, depth: float, mat: Material, uvpm: Vector2, collide: bool) -> void:
	if layout.terrain == null:
		_slab(parent, name, rect, top, depth, mat, uvpm, collide)
		return
	var along_x := rect.size.x >= rect.size.y
	var length := rect.size.x if along_x else rect.size.y
	var steps := maxi(ceili(length / TERRAIN_PIECE), 1)
	var dir := Vector2.RIGHT if along_x else Vector2.DOWN
	var across := Vector2(0, rect.size.y / 2.0) if along_x else Vector2(rect.size.x / 2.0, 0)
	var start := rect.position + across
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body: StaticBody3D
	if collide:
		body = StaticBody3D.new()
		body.name = name
		body.collision_layer = Layers.WORLD
		body.collision_mask = 0
		parent.add_child(body)
	for k in steps:
		var a := start + dir * (length * k / steps)
		var b := start + dir * (length * (k + 1) / steps)
		var ya := layout.height_at(a) + top
		var yb := layout.height_at(b) + top
		# Clockwise seen from above: Godot's front face.
		var c: Array[Vector3] = [Vector3(a.x - across.x, ya, a.y - across.y), Vector3(b.x - across.x, yb, b.y - across.y), Vector3(b.x + across.x, yb, b.y + across.y), Vector3(a.x + across.x, ya, a.y + across.y)]
		if not along_x:
			c = [c[3], c[2], c[1], c[0]]
		var normal := (c[1] - c[0]).cross(c[3] - c[0]).normalized()
		if normal.y < 0.0:
			normal = -normal
		for i: int in [0, 1, 2, 0, 2, 3]:
			st.set_normal(normal)
			st.set_uv(Vector2(c[i].x, c[i].z) * uvpm)
			st.add_vertex(c[i])
		if collide:
			var piece := CollisionShape3D.new()
			var box := BoxShape3D.new()
			var run := a.distance_to(b)
			box.size = Vector3(run + 0.05, depth, across.length() * 2.0) if along_x else Vector3(across.length() * 2.0, depth, run + 0.05)
			piece.shape = box
			var mid := (a + b) / 2.0
			var tilt := atan2(yb - ya, run)
			piece.basis = Basis(Vector3.BACK, tilt) if along_x else Basis(Vector3.RIGHT, -tilt)
			piece.position = Vector3(mid.x, (ya + yb) / 2.0 - depth / 2.0, mid.y)
			body.add_child(piece)
	var mi := MeshInstance3D.new()
	mi.name = name if not collide else "Mesh"
	mi.mesh = st.commit()
	mi.mesh.surface_set_material(0, mat)
	(body if collide else parent).add_child(mi)


## A flat slab whose top face is at `top`; colliding slabs are solid down to their base.
static func _slab(parent: Node3D, name: String, rect: Rect2, top: float, depth: float, mat: Material, uvpm: Vector2, collide: bool) -> void:
	var size := Vector3(rect.size.x, depth, rect.size.y)
	var centre := rect.get_center()
	var pos := Vector3(centre.x, top - depth, centre.y)
	if not collide:
		MeshKit.add_box(parent, name, size, pos, mat, uvpm)
		return
	var body := StaticBody3D.new()
	body.name = name
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	body.position = pos
	parent.add_child(body)
	MeshKit.add_box(body, "Mesh", size, Vector3.ZERO, mat, uvpm)
	MeshKit.add_box_shape(body, size, Vector3.ZERO)


static func _tram(parent: Node3D, track: Dictionary) -> void:
	var rect := EstateLayout.segment_rect({from = track.from, to = track.to, width = TRAM_BED.x})
	_slab(parent, "TramBed", rect, TRAM_BED.y, TRAM_BED.y + 0.05, TexCache.material(&"concrete", 3), Vector2(0.5, 0.5), true)
	var steel := MeshKit.flat(Color("5a5550"))
	for side: float in [-1.0, 1.0]:
		var rail := Rect2(rect.position.x, rect.get_center().y + side * RAIL_GAUGE / 2.0 - 0.04, rect.size.x, 0.08)
		var c := rail.get_center()
		MeshKit.add_box(parent, "Rail%d" % (0 if side < 0 else 1), Vector3(rail.size.x, 0.1, rail.size.y), Vector3(c.x, TRAM_BED.y, c.y), steel)


## A railway track: a ballast bed with sleepers you can walk on, and two steel rails.
static func _railway(parent: Node3D, name: String, rail: Dictionary) -> void:
	var along_x: bool = absf(rail.to.x - rail.from.x) >= absf(rail.to.y - rail.from.y)
	var rect := EstateLayout.segment_rect({from = rail.from, to = rail.to, width = RAIL_BED.x})
	var bed := _bed_material(along_x)
	_slab(parent, name, rect, RAIL_BED.y, RAIL_BED.y + 0.05, bed, Vector2(0.25, 1.0 / RAIL_BED.x) if along_x else Vector2(1.0 / RAIL_BED.x, 0.25), true)
	var steel := MeshKit.flat(Color("6a625a"))
	var centre := rect.get_center()
	for side: float in [-1.0, 1.0]:
		var size := Vector3(rect.size.x, 0.12, 0.07) if along_x else Vector3(0.07, 0.12, rect.size.y)
		var at := Vector3(centre.x, RAIL_BED.y, centre.y + side * RAIL_GAUGE / 2.0) if along_x else Vector3(centre.x + side * RAIL_GAUGE / 2.0, RAIL_BED.y, centre.y)
		MeshKit.add_box(parent, "%sRail%d" % [name, 0 if side < 0 else 1], size, at, steel)


## A railway at a slant: the bed and rails follow the ground, the sleepers lie across the track.
static func _slanted_railway(layout: EstateLayout, batch: SlabBatch, rail: Dictionary) -> void:
	var bed := _with_ends({from = rail.from, to = rail.to, width = RAIL_BED.x})
	_strip_on(layout, batch, bed, RAIL_BED.y, RAIL_BED.y + 0.05, _bed_material(true), Vector2(0.25, 1.0 / RAIL_BED.x), true, true)
	var side_of := LaneGraph.right_of((bed.to - bed.from).normalized())
	for side: float in [-1.0, 1.0]:
		var off: Vector2 = side_of * side * RAIL_GAUGE / 2.0
		_strip_on(layout, batch, {from = bed.from + off, to = bed.to + off, width = 0.07}, RAIL_BED.y + 0.06, 0.12, _steel(), Vector2.ONE, false, false, true, true)


static var _steel_mat: Material


static func _steel() -> Material:
	if _steel_mat == null:
		_steel_mat = MeshKit.flat(Color("6a625a"))
	return _steel_mat


static var _beds: Dictionary = {}


## Ballast with sleepers across the track: rail_bed seed 1 is seed 0 turned a quarter,
## for track along Z.
static func _bed_material(along_x: bool) -> StandardMaterial3D:
	if not _beds.has(along_x):
		_beds[along_x] = TexCache.material(&"rail_bed", 0 if along_x else 1)
	return _beds[along_x]
