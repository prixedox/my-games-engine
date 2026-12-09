class_name TerrainShape
extends RefCounted
## The height of the ground, xz -> y, as plain data: rolling noise (or a measured elevation grid), ridges, flat pads (towns stay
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
## How much steeper than ROAD_GRADE a road can read back through height_at: the grid's bilinear
## posts cut corners where roads kink, meet at a hairpin or leave a pad. Measured, not proven: the
## worst seen is 0.024 over (a 100° hairpin), so a test of a graded road allows
## ROAD_GRADE + GRADE_READ_SLACK.
const GRADE_READ_SLACK := 0.025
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
## A tile's posts are baked in runs this long along X, each against only the roads that reach it.
const BAKE_RUN := 8
## A water's bed lies this far below its surface, and shelves up to just under it at the edge.
const WATER_DEPTH := 2.5
const WATER_SHELF := 6.0
## Out of town a water's banks slope up from its surface to the land over this width; on a pad the
## land stays at the pad's height right to the edge, for an embankment wall.
const WATER_BANK := 10.0
## A road crossing a water keeps its deck at least this far above the surface, ramping up to it.
const BRIDGE_CLEARANCE := 2.0

## {points: PackedVector2Array, height: float, width: float}: the crest's height over the noise,
## falling to nothing `width` metres either side.
var ridges: Array[Dictionary] = []
## {rect: Rect2, height: float, margin: float}: exactly `height` inside, blending over `margin`.
var pads: Array[Dictionary] = []
## {points: PackedVector2Array, width: float, depth: float}: a bed at -depth `width` wide.
var cuts: Array[Dictionary] = []
## {points: PackedVector2Array, width: float, level: float, box: Rect2}: a river or canal whose
## surface lies at `level`, `width` wide; `box` bounds it and its banks.
var waters: Array[Dictionary] = []

## The steepest a graded road climbs (rise over run). A map of a real hilly town raises it so its
## steep streets follow the ground instead of cutting deep through it.
var road_grade := ROAD_GRADE
## Measured ground heights in place of the noise (set_elevation), row by row from z = 0; empty
## for the noise. Ridges, pads, cuts and waters still shape it.
var elevation := PackedFloat32Array()
var _elevation_cols := 0
var _elevation_step := 0.0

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
## Each graded road's lowest and highest level, for _roads_reaching.
var _level_range := PackedVector2Array()


func _init(seed: int) -> void:
	_noise.seed = seed
	_noise.noise_type = FastNoiseLite.TYPE_VALUE_CUBIC
	_noise.frequency = 1.0 / NOISE_SCALE
	_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_noise.fractal_octaves = 3


## Reads the ground from `heights` instead of the noise: a grid `cols` wide, posts `step` m apart
## from (0, 0) along +X then +Z (a real place's elevation model). Read bilinearly, held at its edge.
## Set it before grade().
func set_elevation(heights: PackedFloat32Array, cols: int, step: float) -> void:
	assert(not _graded, "TerrainShape.set_elevation: set it before grade()")
	assert(cols > 1 and heights.size() % cols == 0 and heights.size() / cols > 1, "TerrainShape.set_elevation: heights must be a whole grid of at least 2 x 2")
	elevation = heights
	_elevation_cols = cols
	_elevation_step = step


func add_ridge(points: PackedVector2Array, height: float, width: float) -> void:
	ridges.append({points = points, height = height, width = width})


func add_pad(rect: Rect2, height: float, margin: float) -> void:
	pads.append({rect = rect, height = height, margin = margin})


func add_cut(points: PackedVector2Array, width: float, depth: float) -> void:
	cuts.append({points = points, width = width, depth = depth})


## A river or canal along `points`, `width` wide, its surface at height `level`. Its channel is
## carved through pads and under roads, which cross it as bridges (EstateLayout.height_at gives the
## deck); WaterBuilder draws the surface, walls and railings. Add waters before grade().
func add_water(points: PackedVector2Array, width: float, level: float) -> void:
	assert(not _graded, "TerrainShape.add_water: add waters before grade()")
	var box := Rect2(points[0], Vector2.ZERO)
	for p in points:
		box = box.expand(p)
	waters.append({points = points, width = width, level = level, box = box.grow(width / 2.0 + WATER_BANK + GRID)})


## The water whose channel holds `xz` (within half its width of its line), or {} on dry land.
func water_at(xz: Vector2) -> Dictionary:
	for w: Dictionary in waters:
		if (w.box as Rect2).has_point(xz) and _distance_to_line(xz, w.points) < w.width / 2.0:
			return w
	return {}


## The surface height of the water at `xz`, or NAN on dry land: for anything that floats or sinks.
func water_level_at(xz: Vector2) -> float:
	var w := water_at(xz)
	return NAN if w.is_empty() else w.level


## The level of the roads that reach `xz`, blended as on the ground, or NAN where no road reaches:
## the deck of a bridge, which the ground under it (the channel) does not show.
func road_level_at(xz: Vector2) -> float:
	var total := 0.0
	var sum := 0.0
	for i in _road_cells.near(WorldCells.cell_rect(WorldCells.cell_of(xz)).get_center(), 1.0):
		var r: Dictionary = _roads[i]
		var q := Geometry2D.get_closest_point_to_segment(xz, r.from, r.to)
		var d := xz.distance_to(q)
		if d > r.width / 2.0 + ROAD_VERGE + GRID:
			continue
		var k := 1.0 / ((d + 1.0) * (d + 1.0))
		total += k
		sum += k * _level_along(r, q)
	return NAN if total == 0.0 else sum / total


## Levels each road ({from, to, width}, as EstateLayout.roads) along its length so no stretch climbs
## more than road_grade: the levels hug the ground from below, cutting through humps and bridging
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
	_hold_to_pads(joins)
	# Deep cuttings and high banks reach further out: file each road under the cells its banks touch.
	for i in _roads.size():
		var r: Dictionary = _roads[i]
		var lowest := INF
		var highest := -INF
		for v: float in r.levels:
			lowest = minf(lowest, v)
			highest = maxf(highest, v)
		_level_range.append(Vector2(lowest, highest))
		var deepest := 0.0
		for k in r.levels.size():
			deepest = maxf(deepest, absf(r.ground[k] - r.levels[k]))
		var box := Rect2(r.from, Vector2.ZERO).expand(r.to).grow(r.width / 2.0 + ROAD_VERGE + GRID + maxf(ROAD_BLEND, deepest * BANK_RUN))
		var lo := WorldCells.cell_of(box.position)
		var hi := WorldCells.cell_of(box.end)
		for y in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				_road_cells.add(WorldCells.cell_rect(Vector2i(x, y)).get_center(), i)


## On a pad a road keeps the pad's height exactly; off it, within road_grade of every pad level it
## passes (along the road, through joins), so the climb happens on the open ground between pads.
## Over a water it stays BRIDGE_CLEARANCE above the surface, ramping up to its bridge the same way.
## Pads too far apart in height for the grade get a push_error naming the road.
func _hold_to_pads(joins: Array) -> void:
	# Bounds per level: the road may lie no lower than `low` and no higher than `high`.
	var lows: Array[PackedFloat32Array] = []
	var highs: Array[PackedFloat32Array] = []
	var any_pad := false
	for r: Dictionary in _roads:
		var low := PackedFloat32Array()
		var high := PackedFloat32Array()
		var count: int = r.levels.size()
		for k in count:
			var at: Vector2 = (r.from as Vector2).lerp(r.to, float(k) / maxi(count - 1, 1))
			var pad := _pad_at(at)
			var water := water_at(at)
			var floor_at: float = -INF if water.is_empty() else water.level + BRIDGE_CLEARANCE
			low.append(maxf(floor_at, -INF if pad.is_empty() else pad.height))
			high.append(INF if pad.is_empty() else maxf(pad.height, floor_at))
			any_pad = any_pad or not pad.is_empty() or not water.is_empty()
		lows.append(low)
		highs.append(high)
	if not any_pad:
		return
	# A worklist: only a road whose bounds moved is swept again, and only the roads joined to it.
	var joins_of: Array[PackedInt32Array] = []
	joins_of.resize(_roads.size())
	for n in joins.size():
		joins_of[joins[n][0]].append(n)
		joins_of[joins[n][2]].append(n)
	var queued := PackedByteArray()
	queued.resize(_roads.size())
	queued.fill(1)
	var queue := PackedInt32Array(range(_roads.size()))
	var head := 0
	while head < queue.size():
		var i := queue[head]
		head += 1
		queued[i] = 0
		var r: Dictionary = _roads[i]
		var count: int = r.levels.size()
		if count >= 2:
			var step := road_grade * (r.from as Vector2).distance_to(r.to) / (count - 1)
			var low := lows[i]
			var high := highs[i]
			for k in range(1, count):
				if low[k - 1] - step > low[k] + 0.0001:
					low[k] = low[k - 1] - step
				if high[k - 1] + step < high[k] - 0.0001:
					high[k] = high[k - 1] + step
			for k in range(count - 2, -1, -1):
				if low[k + 1] - step > low[k] + 0.0001:
					low[k] = low[k + 1] - step
				if high[k + 1] + step < high[k] - 0.0001:
					high[k] = high[k + 1] + step
			lows[i] = low
			highs[i] = high
		for n in joins_of[i]:
			var j: Array = joins[n]
			var lo := maxf(lows[j[0]][j[1]], lows[j[2]][j[3]])
			var hi := minf(highs[j[0]][j[1]], highs[j[2]][j[3]])
			for side: Array in [[j[0], j[1]], [j[2], j[3]]]:
				var moved := false
				if lows[side[0]][side[1]] < lo - 0.0001:
					lows[side[0]][side[1]] = lo
					moved = true
				if highs[side[0]][side[1]] > hi + 0.0001:
					highs[side[0]][side[1]] = hi
					moved = true
				if moved and queued[side[0]] == 0:
					queued[side[0]] = 1
					queue.append(side[0])
	for i in _roads.size():
		var r: Dictionary = _roads[i]
		var levels: PackedFloat32Array = r.levels
		for k in levels.size():
			if lows[i][k] > highs[i][k] + 0.01:
				push_error("TerrainShape.grade: road %d from %s to %s joins pads too far apart in height for a %d %% grade (it would need %.1f m at %s); move the pads or lengthen the road" % [i, r.from, r.to, roundi(road_grade * 100.0), lows[i][k] - highs[i][k], (r.from as Vector2).lerp(r.to, float(k) / maxi(levels.size() - 1, 1))])
				break
		for k in levels.size():
			levels[k] = clampf(levels[k], lows[i][k], maxf(highs[i][k], lows[i][k]))
		r.levels = levels


## The pad whose rect holds `p`, or {} off every pad.
func _pad_at(p: Vector2) -> Dictionary:
	for pad: Dictionary in pads:
		if (pad.rect as Rect2).has_point(p):
			return pad
	return {}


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


## The ground at `xz` without the roads' grading, read straight from the land, pads and waters: cheap and
## needs no baked tile, for the distant ground. Off by a road's cutting or embankment.
func rough_height_at(xz: Vector2) -> float:
	var pad := _pad_at(xz)
	return _channel(xz, pad.height if not pad.is_empty() else _banks(xz, _ground(xz, true), waters), waters)


## The height of the ground as the near terrain mesh draws it: each GRID square is two flat triangles,
## split from its -X -Z corner to its +X +Z corner (height_at blends the four corners instead). Paving
## laid over the mesh takes its heights from here, so the ground never shows through it.
func mesh_height_at(xz: Vector2) -> float:
	var cell := WorldCells.cell_of(xz)
	var tile: PackedFloat32Array = _tiles.get(cell, PackedFloat32Array())
	if tile.is_empty():
		tile = _bake(cell)
	# The square's four posts from the cell's own tile, as its chunk of the mesh draws them.
	var local := (xz - Vector2(cell) * WorldCells.SIZE) / GRID
	var n := _cells_per_tile
	var ix := clampi(floori(local.x), 0, n - 1)
	var iz := clampi(floori(local.y), 0, n - 1)
	var fx := local.x - ix
	var fz := local.y - iz
	var row := n + 1
	var h00 := tile[iz * row + ix]
	var h11 := tile[(iz + 1) * row + ix + 1]
	if fx >= fz:
		var h10 := tile[iz * row + ix + 1]
		return h00 + (h10 - h00) * fx + (h11 - h10) * fz
	var h01 := tile[(iz + 1) * row + ix]
	return h00 + (h01 - h00) * fz + (h11 - h01) * fx


## The grid of heights over `cell`, (n+1) x (n+1) posts GRID apart, row by row from its -Z edge.
func tile(cell: Vector2i) -> PackedFloat32Array:
	var t: PackedFloat32Array = _tiles.get(cell, PackedFloat32Array())
	return t if not t.is_empty() else _bake(cell)


## Every baked tile, cell -> heights: what restore_tiles takes back (GroundCache keeps it in a file).
func baked_tiles() -> Dictionary:
	return _tiles


## Takes `tiles` as baked: baked_tiles() of a shape with the same seed, features and graded roads.
func restore_tiles(tiles: Dictionary) -> void:
	_tiles.merge(tiles, true)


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
	var roads: PackedInt32Array = part.roads
	for iz in range(part.row, end):
		# Posts a run of BAKE_RUN at a time, each run blending only the roads that can reach it.
		for x0 in range(0, n + 1, BAKE_RUN):
			var x1 := mini(x0 + BAKE_RUN, n + 1)
			var run := Rect2(origin + Vector2(x0, iz) * GRID, Vector2.ZERO).expand(origin + Vector2(x1 - 1, iz) * GRID)
			var wet := waters.filter(func(w: Dictionary) -> bool: return (w.box as Rect2).intersects(run, true))
			var grounds := PackedFloat64Array()
			var low := INF
			var high := -INF
			for ix in range(x0, x1):
				var p := origin + Vector2(ix, iz) * GRID
				var g := _banks(p, _ground(p, true), wet)
				grounds.append(g)
				low = minf(low, g)
				high = maxf(high, g)
			var near := _roads_reaching(roads, origin + Vector2(x0, iz) * GRID, origin + Vector2(x1 - 1, iz) * GRID, low, high)
			for ix in range(x0, x1):
				var p := origin + Vector2(ix, iz) * GRID
				var pad := _pad_at(p)
				# Inside a pad its height is exact, whatever road runs past; a water's channel is carved
				# through both, so its bridges stand open over it.
				var h: float = pad.height if not pad.is_empty() else _with_roads(p, grounds[ix - x0], near)
				heights[iz * (n + 1) + ix] = _channel(p, h, wet)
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
	var h := _measured(p) if not elevation.is_empty() else _noise.get_noise_2dv(p) * NOISE_AMPLITUDE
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


func _measured(p: Vector2) -> float:
	var rows := elevation.size() / _elevation_cols
	var fx := clampf(p.x / _elevation_step, 0.0, _elevation_cols - 1.001)
	var fz := clampf(p.y / _elevation_step, 0.0, rows - 1.001)
	var i := int(fx)
	var j := int(fz)
	var k := j * _elevation_cols + i
	var top := lerpf(elevation[k], elevation[k + 1], fx - i)
	var bottom := lerpf(elevation[k + _elevation_cols], elevation[k + _elevation_cols + 1], fx - i)
	return lerpf(top, bottom, fz - j)


## `ground` eased down to a water's surface on its banks, out of town (on a pad the land keeps
## the pad's height to the water's edge). `near`: the waters that may reach `p`, in order.
func _banks(p: Vector2, ground: float, near: Array) -> float:
	for w: Dictionary in near:
		if not (w.box as Rect2).has_point(p):
			continue
		var d: float = _distance_to_line(p, w.points) - w.width / 2.0
		if d >= 0.0 and d < WATER_BANK:
			ground = lerpf(w.level, ground, smoothstep(0.0, WATER_BANK, d))
	return ground


## Within a water's width the bed: WATER_DEPTH below its surface in the middle, shelving to just
## under it at the edge; `h` elsewhere. `near`: the waters that may reach `p`.
func _channel(p: Vector2, h: float, near: Array) -> float:
	for w: Dictionary in near:
		if not (w.box as Rect2).has_point(p):
			continue
		var d: float = w.width / 2.0 - _distance_to_line(p, w.points)
		if d > 0.0:
			h = minf(h, w.level - lerpf(0.3, WATER_DEPTH, smoothstep(0.0, WATER_SHELF, d)))
	return h


## `ground` at `p` with the roads' levels laid over it under each road and its verge. Where several
## roads reach (a chain of short pieces, a hairpin, a junction) their levels blend, the nearer road
## counting for more, so the surface runs on smoothly instead of stepping where one takes over.
## Of `roads`, those _with_roads could blend into a post on the run `a` to `b` whose ground lies
## between `low` and `high`: within the road's verge and its widest possible bank (in order, so the
## sums come out exactly as over all of them).
func _roads_reaching(roads: PackedInt32Array, a: Vector2, b: Vector2, low: float, high: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in roads:
		var r: Dictionary = _roads[i]
		var range_of := _level_range[i]
		var bank := maxf(ROAD_BLEND, maxf(high - range_of.x, range_of.y - low) * BANK_RUN)
		var reach: float = r.width / 2.0 + ROAD_VERGE + GRID + bank + 0.01
		var pts := Geometry2D.get_closest_points_between_segments(a, b, r.from, r.to)
		if pts[0].distance_to(pts[1]) < reach:
			out.append(i)
	return out


func _with_roads(p: Vector2, ground: float, roads: PackedInt32Array) -> float:
	var reach := 0.0
	var total := 0.0
	var sum := 0.0
	for i in roads:
		var r: Dictionary = _roads[i]
		var q := Geometry2D.get_closest_point_to_segment(p, r.from, r.to)
		var d := p.distance_to(q)
		# One grid step more, so reading back between posts never dips into the blend on the verge.
		var off: float = d - r.width / 2.0 - ROAD_VERGE - GRID
		var here := _level_along(r, q)
		# A straight bank: the height eases from the road's level to the ground's over `blend`.
		var blend := maxf(ROAD_BLEND, absf(ground - here) * BANK_RUN)
		var w := 1.0 if off <= 0.0 else 1.0 - minf(off / blend, 1.0)
		if w <= 0.0:
			continue
		reach = maxf(reach, w)
		var k := w / ((d + 1.0) * (d + 1.0))
		total += k
		sum += k * here
	return ground if total == 0.0 else lerpf(ground, sum / total, reach)


func _level_along(r: Dictionary, q: Vector2) -> float:
	var levels: PackedFloat32Array = r.levels
	var length: float = (r.from as Vector2).distance_to(r.to)
	var t := 0.0 if length < 0.001 else q.distance_to(r.from) / length * (levels.size() - 1)
	var k := clampi(floori(t), 0, levels.size() - 2) if levels.size() > 1 else 0
	if levels.size() == 1:
		return levels[0]
	return lerpf(levels[k], levels[k + 1], t - k)


## Lowers road `r`'s levels so no step between neighbours climbs more than road_grade; true when
## any level changed.
func _envelope(r: Dictionary) -> bool:
	var levels: PackedFloat32Array = r.levels
	if levels.size() < 2:
		return false
	var step := road_grade * (r.from as Vector2).distance_to(r.to) / (levels.size() - 1)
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
