class_name EstateLayout
extends RefCounted
## A district described as plain data in XZ metres (Vector2.y is world Z).
## Builders turn it into geometry; validate() catches layout mistakes first.

const EDGE_MARGIN := 4.0
const ROAD_CLEARANCE := 1.0
const MIN_FLOORS := 4
const MAX_FLOORS := 13
const PARKED_MIN_GAP := 5.0
const PICKUP_KINDS: Array[StringName] = [
	&"knife", &"bat", &"crowbar", &"pistol", &"sokol", &"shotgun", &"vosa", &"samopal", &"bolt_rifle",
	&"molotov", &"grenade", &"ammo", &"armour",
]
## What a pickup may be: ammo, armour or any weapon WeaponSpecs knows but fists, a game's
## registered weapons included.
static func pickup_kinds() -> Array[StringName]:
	var out: Array[StringName] = [&"ammo", &"armour"]
	for id in WeaponSpecs.order():
		if id != &"fists":
			out.append(id)
	return out


## Flat marks lying on the ground: they never collide, so they may lie on roads.
const DECAL_KINDS: Array[StringName] = [&"litter", &"puddle", &"oil", &"crack", &"patch", &"dirt"]
## What a road or a paved area is surfaced with; roads without `surface` are asphalt.
const SURFACES: Array[StringName] = [&"asphalt", &"cobble", &"concrete", &"gravel"]
const VERGES: Array[StringName] = [&"pavement", &"grass"]
## What a field grows; the terrain under it takes the crop's colour.
const CROPS: Array[StringName] = [&"wheat", &"ploughed", &"meadow", &"rapeseed"]
## What a hedgerow is: a clipped hedge, or a line of poplars.
const HEDGE_KINDS: Array[StringName] = [&"hedge", &"poplars"]
## Most trees per 100 m² a forest may ask for: denser, the crowns merge into one mass anyway.
const MAX_FOREST_DENSITY := 4.0

var size := Vector2(400, 400)
## {rect: Rect2, floors: int, entrances: int, seed: int}
var blocks: Array[Dictionary] = []
## {kind: StringName, rect: Rect2, height: float, seed: int}; ModernBuilder.KINDS and StadiumBuilder.KINDS take their spec instead.
var buildings: Array[Dictionary] = []
## {from: Vector2, to: Vector2, width: float, surface: StringName (optional, one of
## SURFACES), verge: StringName (optional, one of VERGES: &"grass" drops the pavements and kerbs,
## for a country road)}, at any angle.
var roads: Array[Dictionary] = []
## Same shape as roads; flush footpaths.
var paths: Array[Dictionary] = []
var parking: Array[Rect2] = []
## {kind: StringName, pos: Vector2, rot: float, seed: int}
var props: Array[Dictionary] = []
## {kind: StringName, pos: Vector2, rot: float, seed: int}: cars standing on roads or in lots.
var parked: Array[Dictionary] = []
## {kind: StringName (one of pickup_kinds()), pos: Vector2}
var pickups: Array[Dictionary] = []
## {kind: StringName (one of DECAL_KINDS), pos: Vector2, rot: float, size: Vector2, seed: int}:
## size is across and along the decal's own axes, rot turns it about Y.
var decals: Array[Dictionary] = []
## {from: Vector2, to: Vector2}
var tram_track: Dictionary = {}
## Railway track on a ballast bed: {from: Vector2, to: Vector2}, at any angle.
var rails: Array[Dictionary] = []
## Flush paved ground people walk on (squares, yards): {rect: Rect2, surface: StringName}, and for
## any other shape `points: PackedVector2Array`, its outline (area() fills in `rect` as its bounds).
var areas: Array[Dictionary] = []
## Woods on open ground: {rect: Rect2, density: float (trees per 100 m², up to MAX_FOREST_DENSITY),
## seed: int}. The seed sets the mix of broadleaf trees and spruces; no tree grows on a road,
## building, path or other hard ground.
var forests: Array[Dictionary] = []
## Farmland: {rect: Rect2, crop: StringName (one of CROPS)}. Fields colour the terrain, so a layout
## with fields needs one.
var fields: Array[Dictionary] = []
## Field edges and roadside alleys: {points: PackedVector2Array (at least two), kind: StringName
## (one of HEDGE_KINDS)}. Gaps open where a line crosses a road or other hard ground.
var hedges: Array[Dictionary] = []
## Buildings from a map: {points: PackedVector2Array, height: float, look: StringName, seed: int}, any
## shape (OutlineBuilder). Unlike blocks and buildings they are not checked against each other, as a
## town's houses share walls.
var outlines: Array[Dictionary] = []
## Where the zebra crossings are (a real map's marked crossings). Empty: RoadMarkings paints one
## wherever the walk graph crosses a road.
var crossings := PackedVector2Array()
## Named spots the story needs: StringName -> {pos: Vector3, facing: float}, `facing`
## being the yaw a person standing there looks along (0 looks towards -Z).
var places: Dictionary = {}
var spawn := Vector3.ZERO
## The height of the ground, or null for a flat layout at y = 0. Grade it with this layout's roads
## (terrain.grade(roads)) before building.
var terrain: TerrainShape
var chimney := Vector2.ZERO
## Whether build_streamed adds TerrainBuilder.distant's coarse ground past the streamed cells (with
## terrain only); off for a game that draws its own far land.
var distant_ground := true
## A file to keep the built ground in between runs (GroundCache), or "" to build it every time.
var ground_cache := ""


var _grids: Dictionary = {}
## Squares this wide -> the waters whose box touches them, for _on_bridge; rebuilt when the count of
## waters changes.
const WET_CELL := 32.0
var _wet: Dictionary = {}
var _wet_count := -1


## A SegmentGrid over `roads`, `paths`, `rails` or `outlines` (`which`), rebuilt when that array has
## grown, shrunk or moved since the last call.
func grid(which: StringName) -> SegmentGrid:
	var items: Array = get(which)
	var key := [items.size()]
	if not items.is_empty():
		key.append_array([_anchor(items[0]), _anchor(items[items.size() - 1])])
	var cached: Dictionary = _grids.get(which, {})
	if cached.is_empty() or cached.key != key:
		var g: SegmentGrid
		if which == &"outlines":
			g = SegmentGrid.of_rects(items.map(func(o: Dictionary) -> Rect2: return OutlineBuilder.bounds(o.points)))
		elif which == &"rails":
			g = SegmentGrid.of_segments(items.map(func(r: Dictionary) -> Dictionary: return {from = r.from, to = r.to, width = GroundBuilder.RAIL_BED.x}))
		else:
			g = SegmentGrid.of_segments(items)
		cached = {key = key, grid = g}
		_grids[which] = cached
	return cached.grid


static func _anchor(item: Dictionary) -> Vector2:
	return item.points[0] if item.has("points") else item.from + item.to


## The outline covering `p` grown by `grow`, or -1.
func outline_at(p: Vector2, grow: float = 0.0) -> int:
	for i in near(&"outlines", p, grow):
		if OutlineBuilder.covers(outlines[i], p, grow):
			return i
	return -1


## The first road whose footprint (with ROAD_CLEARANCE, and its pavements unless `kerbless`) outline
## `i` overlaps, or -1.
func outline_road(i: int, kerbless := false) -> int:
	var pts: PackedVector2Array = outlines[i].points
	var box := OutlineBuilder.bounds(pts)
	for r in grid(&"roads").near_rect(box.grow(ROAD_CLEARANCE + GroundBuilder.PAVEMENT_WIDTH)):
		var grow := ROAD_CLEARANCE + (0.0 if kerbless else GroundBuilder.verge_width(roads[r]))
		if not segment_rect(roads[r], grow).intersects(box):
			continue
		if not Geometry2D.intersect_polygons(pts, segment_corners(roads[r], grow)).is_empty():
			return r
	return -1


## Indices of roads (or paths, rails: `which`) whose footprint grown by `radius` may reach `p`.
func near(which: StringName, p: Vector2, radius: float = 0.0) -> PackedInt32Array:
	return grid(which).near(p, radius)


## The height of what stands at `xz`: the ground, or the deck where a road crosses a water (the
## ground there is the river bed); 0 on a flat layout.
func height_at(xz: Vector2) -> float:
	if terrain == null:
		return 0.0
	if not terrain.waters.is_empty() and _on_bridge(xz):
		return terrain.road_level_at(xz)
	return terrain.height_at(xz)


## The ground as the near terrain mesh draws it (TerrainShape.mesh_height_at), or a bridge's deck:
## height_at's twin for surfaces laid on the mesh, so the ground never shows through them.
func drawn_height_at(xz: Vector2) -> float:
	if terrain == null:
		return 0.0
	if not terrain.waters.is_empty() and _on_bridge(xz):
		return terrain.road_level_at(xz)
	return terrain.mesh_height_at(xz)


## The terrain's waters whose box holds a WET_CELL square round `xz`, in order: most of a map has none.
func _waters_near(xz: Vector2) -> Array:
	if _wet_count != terrain.waters.size():
		_wet.clear()
		_wet_count = terrain.waters.size()
		for w: Dictionary in terrain.waters:
			var box: Rect2 = w.box
			for x in range(floori(box.position.x / WET_CELL), floori(box.end.x / WET_CELL) + 1):
				for y in range(floori(box.position.y / WET_CELL), floori(box.end.y / WET_CELL) + 1):
					if not _wet.has(Vector2i(x, y)):
						_wet[Vector2i(x, y)] = []
					(_wet[Vector2i(x, y)] as Array).append(w)
	return _wet.get(Vector2i((xz / WET_CELL).floor()), [])


## Whether `xz` lies on a road, with its verge, over a water's channel (TerrainShape.GRID more,
## so the deck runs onto the bank).
func _on_bridge(xz: Vector2) -> bool:
	var water := {}
	for w: Dictionary in _waters_near(xz):
		if (w.box as Rect2).has_point(xz) and TerrainShape._distance_to_line(xz, w.points) < w.width / 2.0 + TerrainShape.GRID:
			water = w
			break
	if water.is_empty():
		return false
	for r in near(&"roads", xz, GroundBuilder.PAVEMENT_WIDTH):
		if on_segment(roads[r], xz, GroundBuilder.verge_width(roads[r])):
			return true
	return false


## The axis-aligned box around a segment ({from, to, width}) and `grow` more each way. For a segment
## along X or Z this is its exact footprint; for a slanted one only its bounds (see on_segment).
static func segment_rect(seg: Dictionary, grow: float = 0.0) -> Rect2:
	var half: float = seg.width / 2.0 + grow
	var r := Rect2(seg.from, Vector2.ZERO).expand(seg.to)
	return r.grow(half)


## Whether a segment runs along X or along Z, so segment_rect is its exact footprint.
static func is_axis_aligned(seg: Dictionary) -> bool:
	return is_equal_approx(seg.from.x, seg.to.x) or is_equal_approx(seg.from.y, seg.to.y)


## Whether `p` lies on a segment ({from, to, width}) grown by `grow`: a box `width` + 2 `grow`
## across, reaching as far past each end as it is half wide (as segment_rect does along X or Z).
static func on_segment(seg: Dictionary, p: Vector2, grow: float = 0.0) -> bool:
	if is_axis_aligned(seg):
		return segment_rect(seg, grow).has_point(p)
	var half: float = seg.width / 2.0 + grow
	var along: Vector2 = seg.to - seg.from
	var length := along.length()
	var u := along / length
	var local: Vector2 = p - seg.from
	var t := local.dot(u)
	return t >= -half and t < length + half and absf(local.cross(u)) < half


## Signed metres from `p` to the edge of a segment's footprint (as on_segment): negative inside.
static func segment_distance(seg: Dictionary, p: Vector2, grow: float = 0.0) -> float:
	var half: float = seg.width / 2.0 + grow
	var along: Vector2 = seg.to - seg.from
	var length := along.length()
	var u := along / length if length > 0.0 else Vector2.RIGHT
	var local: Vector2 = p - seg.from
	# Distances outside the box along and across; both negative inside it.
	var dx := absf(local.dot(u) - length / 2.0) - length / 2.0 - half
	var dy := absf(local.cross(u)) - half
	if dx <= 0.0 and dy <= 0.0:
		return maxf(dx, dy)
	return Vector2(maxf(dx, 0.0), maxf(dy, 0.0)).length()


## A paved area shaped by `points` (any simple polygon), its `rect` the outline's bounds.
static func area(points: PackedVector2Array, surface: StringName) -> Dictionary:
	return {points = points, rect = OutlineBuilder.bounds(points), surface = surface}


## Whether `p` lies on `area` (a rect, or its outline when it has `points`).
static func in_area(area: Dictionary, p: Vector2) -> bool:
	if not (area.rect as Rect2).has_point(p):
		return false
	return not area.has("points") or Geometry2D.is_point_in_polygon(p, area.points)


## A segment's footprint (as on_segment) as four corners, clockwise seen from above.
static func segment_corners(seg: Dictionary, grow: float = 0.0) -> PackedVector2Array:
	var half: float = seg.width / 2.0 + grow
	var u: Vector2 = (seg.to - seg.from).normalized()
	var side := Vector2(-u.y, u.x) * half
	var a: Vector2 = seg.from - u * half
	var b: Vector2 = seg.to + u * half
	return PackedVector2Array([a - side, b - side, b + side, a + side])


## Whether a segment's footprint grown by `grow` overlaps `rect` (touching edges do not count).
static func segment_hits_rect(seg: Dictionary, rect: Rect2, grow: float = 0.0) -> bool:
	if is_axis_aligned(seg):
		return segment_rect(seg, grow).intersects(rect)
	var box := segment_corners(seg, grow)
	var quad := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	var u: Vector2 = (seg.to - seg.from).normalized()
	for axis: Vector2 in [Vector2.RIGHT, Vector2.DOWN, u, Vector2(-u.y, u.x)]:
		var a := _project(box, axis)
		var b := _project(quad, axis)
		if a.y <= b.x or b.y <= a.x:
			return false
	return true


static func _project(pts: PackedVector2Array, axis: Vector2) -> Vector2:
	var lo := INF
	var hi := -INF
	for p in pts:
		var d := p.dot(axis)
		lo = minf(lo, d)
		hi = maxf(hi, d)
	return Vector2(lo, hi)


func road_rect(i: int) -> Rect2:
	return segment_rect(roads[i], ROAD_CLEARANCE)


## [{name: String, rect: Rect2}] for every block and building.
func footprints() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in blocks.size():
		out.append({name = "block %d" % i, rect = blocks[i].rect})
	for i in buildings.size():
		out.append({name = "building %d (%s)" % [i, buildings[i].kind], rect = buildings[i].rect})
	return out


## Like footprints, but only where nobody can stand: a modern building's courtyard, yard,
## forecourt or shed floor is left out (ModernBuilder.solid_rects).
func solid_footprints() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in blocks.size():
		out.append({name = "block %d" % i, rect = blocks[i].rect})
	for i in buildings.size():
		var name := "building %d (%s)" % [i, buildings[i].kind]
		if not buildings[i].kind in ModernBuilder.KINDS:
			out.append({name = name, rect = buildings[i].rect})
			continue
		for r: Rect2 in ModernBuilder.solid_rects(buildings[i]):
			out.append({name = name, rect = r})
	return out


## True when a circle of `clearance` around `pos` touches no solid footprint, road or parking lot.
func is_point_free(pos: Vector2, clearance: float) -> bool:
	for f: Dictionary in solid_footprints():
		if f.rect.grow(clearance).has_point(pos):
			return false
	for i in near(&"roads", pos, ROAD_CLEARANCE + clearance):
		if on_segment(roads[i], pos, ROAD_CLEARANCE + clearance):
			return false
	for p: Rect2 in parking:
		if p.grow(clearance).has_point(pos):
			return false
	if outline_at(pos, clearance) >= 0:
		return false
	return Rect2(Vector2.ZERO, size).grow(-EDGE_MARGIN - clearance).has_point(pos)


## "" when the layout is buildable, else what is wrong and where.
func validate() -> String:
	var bounds := Rect2(Vector2.ZERO, size).grow(-EDGE_MARGIN)
	var feet := footprints()
	for i in blocks.size():
		var floors: int = blocks[i].floors
		if floors < MIN_FLOORS or floors > MAX_FLOORS:
			return "block %d has %d floors, expected %d..%d" % [i, floors, MIN_FLOORS, MAX_FLOORS]
	for i in buildings.size():
		if buildings[i].kind in ModernBuilder.KINDS:
			var err := ModernBuilder.check(buildings[i])
			if err != "":
				return "building %d: %s" % [i, err]
		if buildings[i].kind in StadiumBuilder.KINDS:
			var err := StadiumBuilder.check(buildings[i])
			if err != "":
				return "building %d: %s" % [i, err]
	for i in feet.size():
		var f: Dictionary = feet[i]
		if not bounds.encloses(f.rect):
			return "%s is outside the %dx%d estate (keep %.0f m from the edge): %s" % [f.name, size.x, size.y, EDGE_MARGIN, f.rect]
		for j in i:
			if f.rect.intersects(feet[j].rect):
				return "%s overlaps %s: move one of them" % [f.name, feet[j].name]
		for r in grid(&"roads").near_rect(f.rect.grow(ROAD_CLEARANCE)):
			if segment_hits_rect(roads[r], f.rect, ROAD_CLEARANCE):
				return "%s overlaps road %d (including %.0f m clearance): move it off the road" % [f.name, r, ROAD_CLEARANCE]
	for i in props.size():
		var p: Dictionary = props[i]
		for f: Dictionary in solid_footprints():
			if f.rect.has_point(p.pos):
				return "prop %d (%s) at %s is inside %s" % [i, p.kind, p.pos, f.name]
		for r in near(&"roads", p.pos, ROAD_CLEARANCE):
			if on_segment(roads[r], p.pos, ROAD_CLEARANCE):
				return "prop %d (%s) at %s is on road %d" % [i, p.kind, p.pos, r]
	for i in parked.size():
		var car: Dictionary = parked[i]
		if not _on_road_or_lot(car.pos):
			return "parked car %d (%s) at %s is not on a road or parking lot" % [i, car.kind, car.pos]
		for j in i:
			var gap: float = car.pos.distance_to(parked[j].pos)
			if gap < PARKED_MIN_GAP:
				return "parked car %d is %.1f m from parked car %d; keep them %.0f m apart" % [i, gap, j, PARKED_MIN_GAP]
	for i in pickups.size():
		var pk: Dictionary = pickups[i]
		if not pk.kind in pickup_kinds():
			return "pickup %d has unknown kind '%s', expected one of %s" % [i, pk.kind, pickup_kinds()]
		if not is_point_free(pk.pos, 0.5):
			return "pickup %d (%s) at %s is in a building, road or parking lot, or off the estate" % [i, pk.kind, pk.pos]
	for i in decals.size():
		var d: Dictionary = decals[i]
		if not d.kind in DECAL_KINDS:
			return "decal %d has unknown kind '%s', expected one of %s" % [i, d.kind, DECAL_KINDS]
		if not Rect2(Vector2.ZERO, size).has_point(d.pos):
			return "decal %d (%s) at %s is off the estate" % [i, d.kind, d.pos]
	for i in roads.size():
		if not roads[i].get("surface", &"asphalt") in SURFACES:
			return "road %d has unknown surface '%s', expected one of %s" % [i, roads[i].surface, SURFACES]
		if not roads[i].get("verge", &"pavement") in VERGES:
			return "road %d has unknown verge '%s', expected one of %s" % [i, roads[i].verge, VERGES]
	for i in areas.size():
		if not areas[i].surface in SURFACES:
			return "area %d has unknown surface '%s', expected one of %s" % [i, areas[i].surface, SURFACES]
		if not Rect2(Vector2.ZERO, size).encloses(areas[i].rect):
			return "area %d %s reaches off the estate" % [i, areas[i].rect]
		if areas[i].has("points"):
			var pts: PackedVector2Array = areas[i].points
			if pts.size() < 3 or Geometry2D.triangulate_polygon(pts).is_empty():
				return "area %d's outline is not a simple polygon" % i
			if not (areas[i].rect as Rect2).grow(0.01).encloses(OutlineBuilder.bounds(pts)):
				return "area %d's rect %s does not hold its outline; make it with EstateLayout.area()" % [i, areas[i].rect]
	var estate := Rect2(Vector2.ZERO, size).grow(-EDGE_MARGIN)
	for i in outlines.size():
		var err := OutlineBuilder.check(outlines[i])
		if err != "":
			return "outline %d: %s" % [i, err]
		if not estate.encloses(OutlineBuilder.bounds(outlines[i].points)):
			return "outline %d is outside the %dx%d estate (keep %.0f m from the edge)" % [i, size.x, size.y, EDGE_MARGIN]
		var r := outline_road(i, true)
		if r >= 0:
			return "outline %d overlaps road %d (including %.0f m clearance): move it off the road" % [i, r, ROAD_CLEARANCE]
	var countryside := _validate_countryside()
	if countryside != "":
		return countryside
	for name: StringName in places:
		var at: Vector3 = places[name].pos
		if not is_walkable(Vector2(at.x, at.z)):
			return "place '%s' at %s is not on walkable ground: move it out of buildings and roads" % [name, at]
	var spawn_2d := Vector2(spawn.x, spawn.z)
	if not is_point_free(spawn_2d, 0.5):
		return "spawn %s is blocked by a building, road or parking lot, or is outside the estate" % spawn
	return ""


func _validate_countryside() -> String:
	var estate := Rect2(Vector2.ZERO, size)
	for i in forests.size():
		var f: Dictionary = forests[i]
		if not estate.encloses(f.rect):
			return "forest %d %s reaches off the estate" % [i, f.rect]
		if f.density <= 0.0 or f.density > MAX_FOREST_DENSITY:
			return "forest %d has density %.2f, expected more than 0 and at most %.1f trees per 100 m²" % [i, f.density, MAX_FOREST_DENSITY]
	if not fields.is_empty() and terrain == null:
		return "the layout has fields but no terrain: fields colour the terrain, so give it a TerrainShape"
	for i in fields.size():
		if not fields[i].crop in CROPS:
			return "field %d has unknown crop '%s', expected one of %s" % [i, fields[i].crop, CROPS]
		if not estate.encloses(fields[i].rect):
			return "field %d %s reaches off the estate" % [i, fields[i].rect]
	if terrain != null:
		for i in terrain.waters.size():
			var w: Dictionary = terrain.waters[i]
			if w.points.size() < 2 or w.width <= 0.0:
				return "water %d needs at least 2 points and a width above 0 (has %d points, width %.1f)" % [i, w.points.size(), w.width]
			for p: Vector2 in w.points:
				if not estate.has_point(p):
					return "water %d point %s is off the estate" % [i, p]
	for i in hedges.size():
		var h: Dictionary = hedges[i]
		if not h.kind in HEDGE_KINDS:
			return "hedge %d has unknown kind '%s', expected one of %s" % [i, h.kind, HEDGE_KINDS]
		if h.points.size() < 2:
			return "hedge %d has %d points, expected at least 2" % [i, h.points.size()]
		for p: Vector2 in h.points:
			if not estate.has_point(p):
				return "hedge %d point %s is off the estate" % [i, p]
	return ""


## True where someone can stand: on the estate, off every carriageway and railway,
## and outside every building.
func is_walkable(pos: Vector2) -> bool:
	if not Rect2(Vector2.ZERO, size).grow(-EDGE_MARGIN).has_point(pos):
		return false
	for f: Dictionary in solid_footprints():
		if f.rect.grow(0.3).has_point(pos):
			return false
	if outline_at(pos, 0.3) >= 0:
		return false
	for r in near(&"roads", pos):
		if on_segment(roads[r], pos):
			return false
	for r in near(&"rails", pos):
		if on_segment({from = rails[r].from, to = rails[r].to, width = GroundBuilder.RAIL_BED.x}, pos):
			return false
	return true


func _on_road_or_lot(pos: Vector2) -> bool:
	for r in near(&"roads", pos):
		if on_segment(roads[r], pos):
			return true
	for lot: Rect2 in parking:
		if lot.has_point(pos):
			return true
	return false
