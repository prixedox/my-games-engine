class_name TerrainShape
extends RefCounted
## The height of the ground, xz -> y, as plain data: rolling noise, ridges, flat pads (towns stay
## at their pad's height exactly), cuts (a river bed) and the layout's roads graded on top.
## Heights are baked lazily per WorldCells cell into a GRID-metre grid and read back bilinearly,
## so height_at costs a few µs.
##
## Build it, add ridges, pads and cuts, then grade(roads) once before the first height_at.

const GRID := 4.0
const NOISE_AMPLITUDE := 5.0
## Wavelength of the noise's broadest layer, in metres.
const NOISE_SCALE := 400.0
const ROAD_GRADE := 0.08
## Ground this far either side of a road's edge is the road's own level...
const ROAD_VERGE := 4.0
## ...and blends into the terrain over this much more, or wider where the road runs far above or
## below the ground: a cutting's or embankment's bank is never steeper than 1 in BANK_RUN.
const ROAD_BLEND := 12.0
const BANK_RUN := 1.5
## A cut's banks slope from its bed to the terrain over this width either side.
const CUT_BANK := 10.0
## A road end this close to another road joins it, so the two share a level there.
const ROAD_JOIN := 1.5

## {points: PackedVector2Array, height: float, width: float}: the crest's height over the noise,
## falling to nothing `width` metres either side.
var ridges: Array[Dictionary] = []
## {rect: Rect2, height: float, margin: float}: exactly `height` inside, blending over `margin`.
var pads: Array[Dictionary] = []
## {points: PackedVector2Array, width: float, depth: float}: a bed at -depth `width` wide.
var cuts: Array[Dictionary] = []

var _noise := FastNoiseLite.new()
var _cells_per_tile := int(WorldCells.SIZE / GRID)
## Vector2i cell -> PackedFloat32Array of (n+1)^2 heights.
var _tiles: Dictionary = {}
## Per graded road: {from, to, width, levels: PackedFloat32Array every GRID along}.
var _roads: Array[Dictionary] = []
var _road_cells := CellIndex.new()
## Cell -> {heights, row, roads}: a tile being baked a few rows at a time.
var _partial: Dictionary = {}
var _graded := false


func _init(seed: int) -> void:
	_noise.seed = seed
	_noise.noise_type = FastNoiseLite.TYPE_VALUE_CUBIC
	_noise.frequency = 1.0 / NOISE_SCALE
	_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_noise.fractal_octaves = 3


func add_ridge(points: PackedVector2Array, height: float, width: float) -> void:
	ridges.append({points = points, height = height, width = width})


func add_pad(rect: Rect2, height: float, margin: float) -> void:
	pads.append({rect = rect, height = height, margin = margin})


func add_cut(points: PackedVector2Array, width: float, depth: float) -> void:
	cuts.append({points = points, width = width, depth = depth})


## Levels each road ({from, to, width}, as EstateLayout.roads) along its length so no stretch climbs
## more than ROAD_GRADE: the levels hug the ground from below, cutting through humps and bridging
## nothing (a cut under a road is not felt by it). Roads that meet share their level there.
func grade(roads: Array[Dictionary]) -> void:
	assert(not _graded, "TerrainShape.grade: called twice")
	_graded = true
	for road: Dictionary in roads:
		var from: Vector2 = road.from
		var to: Vector2 = road.to
		var steps := maxi(ceili(from.distance_to(to) / GRID), 1)
		var levels := PackedFloat32Array()
		for k in steps + 1:
			levels.append(_ground(from.lerp(to, float(k) / steps), false))
		_roads.append({from = from, to = to, width = float(road.width), levels = levels, ground = levels.duplicate()})
	var reach := ROAD_VERGE + GRID + ROAD_BLEND
	for i in _roads.size():
		var r: Dictionary = _roads[i]
		var box := Rect2(r.from, Vector2.ZERO).expand(r.to).grow(r.width / 2.0 + reach)
		var lo := WorldCells.cell_of(box.position)
		var hi := WorldCells.cell_of(box.end)
		for y in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				_road_cells.add(WorldCells.cell_rect(Vector2i(x, y)).get_center(), i)
	var joins := _joins()
	var changed := true
	while changed:
		changed = false
		for r: Dictionary in _roads:
			changed = _envelope(r) or changed
		for j: Array in joins:
			var a: Dictionary = _roads[j[0]]
			var b: Dictionary = _roads[j[2]]
			var low := minf(a.levels[j[1]], b.levels[j[3]])
			if a.levels[j[1]] > low or b.levels[j[3]] > low:
				a.levels[j[1]] = low
				b.levels[j[3]] = low
				changed = true
	# Deep cuttings and high banks reach further out: file each road under the cells its banks touch.
	for i in _roads.size():
		var r: Dictionary = _roads[i]
		var deepest := 0.0
		for k in r.levels.size():
			deepest = maxf(deepest, absf(r.ground[k] - r.levels[k]))
		var box := Rect2(r.from, Vector2.ZERO).expand(r.to).grow(r.width / 2.0 + ROAD_VERGE + GRID + maxf(ROAD_BLEND, deepest * BANK_RUN))
		var lo := WorldCells.cell_of(box.position)
		var hi := WorldCells.cell_of(box.end)
		for y in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				_road_cells.add(WorldCells.cell_rect(Vector2i(x, y)).get_center(), i)


func height_at(xz: Vector2) -> float:
	var cell := WorldCells.cell_of(xz)
	var tile: PackedFloat32Array = _tiles.get(cell, PackedFloat32Array())
	if tile.is_empty():
		tile = _bake(cell)
	var local := (xz - Vector2(cell) * WorldCells.SIZE) / GRID
	var n := _cells_per_tile
	var ix := clampi(floori(local.x), 0, n - 1)
	var iz := clampi(floori(local.y), 0, n - 1)
	var fx := local.x - ix
	var fz := local.y - iz
	var row := n + 1
	var a := lerpf(tile[iz * row + ix], tile[iz * row + ix + 1], fx)
	var b := lerpf(tile[(iz + 1) * row + ix], tile[(iz + 1) * row + ix + 1], fx)
	return lerpf(a, b, fz)


## The grid of heights over `cell`, (n+1) x (n+1) posts GRID apart, row by row from its -Z edge.
func tile(cell: Vector2i) -> PackedFloat32Array:
	var t: PackedFloat32Array = _tiles.get(cell, PackedFloat32Array())
	return t if not t.is_empty() else _bake(cell)


## Whether `cell`'s heights are baked, so reading them costs nothing more.
func is_baked(cell: Vector2i) -> bool:
	return _tiles.has(cell)


## Bakes up to `rows` more rows of `cell`'s grid, so a streamer can spread the work over frames;
## true once the whole tile is baked.
func bake_rows(cell: Vector2i, rows: int) -> bool:
	assert(_graded, "TerrainShape: grade(roads) before reading heights")
	if _tiles.has(cell):
		return true
	var n := _cells_per_tile
	var part: Dictionary = _partial.get(cell, {})
	if part.is_empty():
		part = {heights = PackedFloat32Array(), row = 0, roads = _road_cells.near(WorldCells.cell_rect(cell).get_center(), 1.0)}
		part.heights.resize((n + 1) * (n + 1))
		_partial[cell] = part
	var heights: PackedFloat32Array = part.heights
	var origin := Vector2(cell) * WorldCells.SIZE
	var end := mini(part.row + rows, n + 1)
	for iz in range(part.row, end):
		for ix in n + 1:
			var p := origin + Vector2(ix, iz) * GRID
			heights[iz * (n + 1) + ix] = _with_roads(p, _ground(p, true), part.roads)
	part.heights = heights
	part.row = end
	if end < n + 1:
		return false
	_partial.erase(cell)
	_tiles[cell] = heights
	return true


func _bake(cell: Vector2i) -> PackedFloat32Array:
	while not bake_rows(cell, _cells_per_tile + 1):
		pass
	return _tiles[cell]


## Noise and ridges, then cuts (when `with_cuts`), then pads, which win.
func _ground(p: Vector2, with_cuts: bool) -> float:
	var h := _noise.get_noise_2dv(p) * NOISE_AMPLITUDE
	for r: Dictionary in ridges:
		var d := _distance_to_line(p, r.points)
		if d < r.width:
			# A rounded crest: cosine falloff to the foot.
			h += r.height * (0.5 + 0.5 * cos(PI * d / r.width))
	if with_cuts:
		for c: Dictionary in cuts:
			var d: float = _distance_to_line(p, c.points) - c.width / 2.0
			if d < CUT_BANK:
				h = lerpf(-c.depth, h, smoothstep(0.0, CUT_BANK, d)) if d > 0.0 else -c.depth
	for pad: Dictionary in pads:
		var r: Rect2 = pad.rect
		var d := p.distance_to(p.clamp(r.position, r.end))
		if d < pad.margin:
			h = lerpf(pad.height, h, smoothstep(0.0, pad.margin, d))
	return h


## `ground` at `p` with the nearest road's level laid over it under the road and its verge.
func _with_roads(p: Vector2, ground: float, roads: PackedInt32Array) -> float:
	var best_w := 0.0
	var level := ground
	for i in roads:
		var r: Dictionary = _roads[i]
		var q := Geometry2D.get_closest_point_to_segment(p, r.from, r.to)
		# One grid step more, so reading back between posts never dips into the blend on the verge.
		var off: float = p.distance_to(q) - r.width / 2.0 - ROAD_VERGE - GRID
		var here := _level_along(r, q)
		# A straight bank: the height eases from the road's level to the ground's over `blend`.
		var blend := maxf(ROAD_BLEND, absf(ground - here) * BANK_RUN)
		var w := 1.0 if off <= 0.0 else 1.0 - minf(off / blend, 1.0)
		if w > best_w:
			best_w = w
			level = here
	return lerpf(ground, level, best_w)


func _level_along(r: Dictionary, q: Vector2) -> float:
	var levels: PackedFloat32Array = r.levels
	var length: float = (r.from as Vector2).distance_to(r.to)
	var t := 0.0 if length < 0.001 else q.distance_to(r.from) / length * (levels.size() - 1)
	var k := clampi(floori(t), 0, levels.size() - 2) if levels.size() > 1 else 0
	if levels.size() == 1:
		return levels[0]
	return lerpf(levels[k], levels[k + 1], t - k)


## Lowers road `r`'s levels so no step between neighbours climbs more than ROAD_GRADE; true when
## any level changed.
func _envelope(r: Dictionary) -> bool:
	var levels: PackedFloat32Array = r.levels
	if levels.size() < 2:
		return false
	var step := ROAD_GRADE * (r.from as Vector2).distance_to(r.to) / (levels.size() - 1)
	var changed := false
	for k in range(1, levels.size()):
		if levels[k] > levels[k - 1] + step + 0.0001:
			levels[k] = levels[k - 1] + step
			changed = true
	for k in range(levels.size() - 2, -1, -1):
		if levels[k] > levels[k + 1] + step + 0.0001:
			levels[k] = levels[k + 1] + step
			changed = true
	r.levels = levels
	return changed


## [road a, level index on a, road b, level index on b] where an end of one road meets another road.
func _joins() -> Array:
	var out := []
	for a in _roads.size():
		for end: Vector2 in [_roads[a].from, _roads[a].to]:
			var ka: int = 0 if end == _roads[a].from else _roads[a].levels.size() - 1
			for b in _road_cells.near(end, ROAD_JOIN):
				if b == a:
					continue
				var rb: Dictionary = _roads[b]
				var q := Geometry2D.get_closest_point_to_segment(end, rb.from, rb.to)
				if q.distance_to(end) > ROAD_JOIN + rb.width / 2.0:
					continue
				var length: float = (rb.from as Vector2).distance_to(rb.to)
				var kb := 0 if length < 0.001 else roundi(q.distance_to(rb.from) / length * (rb.levels.size() - 1))
				out.append([a, ka, b, kb])
	return out


static func _distance_to_line(p: Vector2, points: PackedVector2Array) -> float:
	var best := INF
	for k in range(points.size() - 1):
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, points[k], points[k + 1])))
	return best
