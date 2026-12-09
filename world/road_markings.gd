class_name RoadMarkings
extends RefCounted
## White paint on the asphalt roads: a dashed centre line and solid edge lines along every lane, a stop
## line where a lane meets a junction, and zebra stripes at the layout's `crossings`, or wherever the walk
## graph crosses a road when it has none.

const DASH := 3.0
const GAP := 3.0
const LINE_WIDTH := 0.12
## The edge line runs this far in from the kerb.
const EDGE_IN := 0.35
const STOP_DEPTH := 0.4
const ZEBRA_STRIPE := 0.5
const ZEBRA_PITCH := 1.0
const ZEBRA_LENGTH := 3.0
## A crossing link this square to its road (|cos| below) is striped; corner-to-corner diagonals are not.
const SQUARE_ENOUGH := 0.35
const ZEBRA_MERGE := 5.0
## Above the road's top: high enough not to flicker into it at a distance.
const LIFT := 0.012
## Paint is gathered into one mesh per square this wide, so far squares are culled.
const CHUNK := 64.0


## The markings for `layout`'s asphalt roads, under a node named "RoadMarkings".
static func build(layout: EstateLayout) -> Node3D:
	var root := Node3D.new()
	root.name = "RoadMarkings"
	var chunks: Dictionary = {}
	var lanes := LaneGraph.from_layout(layout)
	for i in lanes.lanes.size():
		var lane: Dictionary = lanes.lanes[i]
		if layout.roads[lane.road].get("surface", &"asphalt") != &"asphalt":
			continue
		_lane_lines(chunks, layout, lanes, i)
	if layout.crossings.is_empty():
		_zebras(chunks, layout, WalkGraph.from_layout(layout))
	else:
		_mapped_zebras(chunks, layout)
	var mat := material()
	for key: Vector2i in chunks:
		var mesh := ArrayMesh.new()
		(chunks[key] as MeshParts).commit_to(mesh, mat)
		var mi := MeshInstance3D.new()
		mi.name = "Paint_%d_%d" % [key.x, key.y]
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	return root


static var _material: StandardMaterial3D


## Worn white road paint.
static func material() -> StandardMaterial3D:
	if _material == null:
		_material = TexCache.material(&"road_paint", 0)
		_material.vertex_color_use_as_albedo = false
		_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		_material.alpha_scissor_threshold = 0.5
		_material.roughness = 0.7
	return _material


## Lane `i`'s half of the centre line (dashed), its edge line and, at a junction, its stop line.
static func _lane_lines(chunks: Dictionary, layout: EstateLayout, lanes: LaneGraph, i: int) -> void:
	var lane: Dictionary = lanes.lanes[i]
	var pts: PackedVector2Array = lane.points
	var dir: Vector2 = lane.dir
	var right := LaneGraph.right_of(dir)
	var a := pts[0]
	var b := pts[pts.size() - 1]
	var centre: Vector2 = -right * lane.offset
	var edge: Vector2 = right * (lane.width / 2.0 - EDGE_IN - lane.offset)
	# Both lanes of a piece run along the centre line: only one of the pair dashes it.
	if _first_of_pair(lanes, i):
		var length := a.distance_to(b)
		var d := GAP / 2.0
		while d < length:
			_strip(chunks, layout, a + centre + dir * d, a + centre + dir * minf(d + DASH, length), LINE_WIDTH)
			d += DASH + GAP
	_strip(chunks, layout, a + edge, b + edge, LINE_WIDTH)
	var to_junction := false
	for n in lanes.next[i]:
		to_junction = to_junction or lanes.lanes[n].piece != lane.piece
	to_junction = to_junction and not lanes.ends_in_bend(i)
	if to_junction:
		var mid := b - dir * STOP_DEPTH / 2.0
		_strip(chunks, layout, mid + centre, mid + edge, STOP_DEPTH)


static func _first_of_pair(lanes: LaneGraph, i: int) -> bool:
	for j in lanes.pieces[lanes.lanes[i].piece]:
		if j != i:
			return i < j
	return true


## Stripes along each walk-graph link that crosses an asphalt road about squarely, its middle on the
## road: a zebra crossing. Links crossing within ZEBRA_MERGE of one already striped share its stripes.
static func _zebras(chunks: Dictionary, layout: EstateLayout, walk: WalkGraph) -> void:
	var roads: Array[Dictionary] = []
	for road: Dictionary in layout.roads:
		roads.append({road = road, dir = (road.to - road.from).normalized(), asphalt = road.get("surface", &"asphalt") == &"asphalt"})
	# Striped middles by ZEBRA_MERGE cell, so each link checks only its neighbours.
	var done := {}
	for i in walk.points.size():
		for j in walk.neighbours[i]:
			if j < i:
				continue
			var p := walk.points[i]
			var q := walk.points[j]
			var mid := (p + q) / 2.0
			var dir := (q - p).normalized()
			var on: Array[Dictionary] = []
			for k in layout.near(&"roads", mid):
				var r: Dictionary = roads[k]
				if r.asphalt and EstateLayout.on_segment(r.road, mid) and absf(dir.dot(r.dir)) < SQUARE_ENOUGH:
					on.append(r)
			if on.is_empty() or _striped_near(done, mid):
				continue
			_mark_striped(done, mid)
			_zebra(chunks, layout, on[0].road, p, q)


## A zebra straight across the asphalt road under each of the layout's crossings; one on no such road
## is skipped. Crossings within ZEBRA_MERGE of one already painted share its stripes.
static func _mapped_zebras(chunks: Dictionary, layout: EstateLayout) -> void:
	var done := {}
	for at in layout.crossings:
		var road := {}
		for k in layout.near(&"roads", at):
			var r: Dictionary = layout.roads[k]
			if r.get("surface", &"asphalt") == &"asphalt" and EstateLayout.on_segment(r, at):
				road = r
				break
		if road.is_empty() or _striped_near(done, at):
			continue
		_mark_striped(done, at)
		var dir: Vector2 = (road.to - road.from).normalized()
		# Onto the road's middle line, so the stripes span it kerb to kerb.
		var mid: Vector2 = road.from + dir * dir.dot(at - road.from)
		var half := LaneGraph.right_of(dir) * (float(road.width) / 2.0 + 1.0)
		_zebra(chunks, layout, road, mid - half, mid + half)


## Stripes ZEBRA_PITCH apart along `p` to `q`, each ZEBRA_LENGTH long across it, where they are on `road`.
static func _zebra(chunks: Dictionary, layout: EstateLayout, road: Dictionary, p: Vector2, q: Vector2) -> void:
	var dir := (q - p).normalized()
	var across := LaneGraph.right_of(dir) * ZEBRA_LENGTH / 2.0
	var length := p.distance_to(q)
	var t := ZEBRA_PITCH / 2.0
	while t < length:
		var at := p + dir * t
		if EstateLayout.on_segment(road, at, -0.3):
			_strip(chunks, layout, at - across, at + across, ZEBRA_STRIPE)
		t += ZEBRA_PITCH


## Notes a zebra's middle in `done`, by ZEBRA_MERGE cell. (A packed array in a Dictionary is a copy, so
## it is stored back.)
static func _mark_striped(done: Dictionary, mid: Vector2) -> void:
	var cell := Vector2i((mid / ZEBRA_MERGE).floor())
	var mids: PackedVector2Array = done.get(cell, PackedVector2Array())
	mids.append(mid)
	done[cell] = mids


static func _striped_near(done: Dictionary, mid: Vector2) -> bool:
	var cell := Vector2i((mid / ZEBRA_MERGE).floor())
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			for m: Vector2 in done.get(cell + Vector2i(dx, dy), PackedVector2Array()):
				if m.distance_to(mid) < ZEBRA_MERGE:
					return true
	return false


## A flat strip of paint `width` wide from `a` to `b` on the road; with terrain, in pieces on the
## near mesh's triangles, each corner on the road as drawn (EstateLayout.drawn_height_at).
static func _strip(chunks: Dictionary, layout: EstateLayout, a: Vector2, b: Vector2, width: float) -> void:
	var along := b - a
	if along.length() < 0.01:
		return
	var dir := along.normalized()
	var side := LaneGraph.right_of(dir) * width / 2.0
	var key := Vector2i(floori((a.x + b.x) / 2.0 / CHUNK), floori((a.y + b.y) / 2.0 / CHUNK))
	if not chunks.has(key):
		chunks[key] = MeshParts.new()
	var parts: MeshParts = chunks[key]
	var top := GroundBuilder.ROAD_TOP + LIFT
	var c := PackedVector2Array([a - side, b - side, b + side, a + side])
	# Clockwise seen from above: Godot's front face. On terrain each half is cut along the near
	# mesh's squares and diagonals, so every piece lies on one of its triangles, as the road does.
	for tri: PackedVector2Array in [PackedVector2Array([c[0], c[1], c[2]]), PackedVector2Array([c[0], c[2], c[3]])]:
		var pieces: Array[PackedVector2Array] = [tri]
		if layout.terrain != null:
			pieces = GroundBuilder._on_grid(tri, TerrainShape.GRID)
		for piece in pieces:
			for k in range(1, piece.size() - 1):
				for p: Vector2 in [piece[0], piece[k], piece[k + 1]]:
					# U along at half scale, V across, as one stripe's texture runs.
					var uv := Vector2((p - c[0]).dot(dir) / 2.0, (p - c[0]).dot(side.normalized()))
					parts.add(Vector3(p.x, layout.drawn_height_at(p) + top, p.y), Vector3.UP, uv, Color.WHITE)
