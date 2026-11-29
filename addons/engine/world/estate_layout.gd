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
## for a country road)}, axis-aligned.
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
## Railway track on a ballast bed: {from: Vector2, to: Vector2}, axis-aligned.
var rails: Array[Dictionary] = []
## Flush paved ground people walk on (squares, yards): {rect: Rect2, surface: StringName}.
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
## Named spots the story needs: StringName -> {pos: Vector3, facing: float}, `facing`
## being the yaw a person standing there looks along (0 looks towards -Z).
var places: Dictionary = {}
var spawn := Vector3.ZERO
## The height of the ground, or null for a flat layout at y = 0. Grade it with this layout's roads
## (terrain.grade(roads)) before building.
var terrain: TerrainShape
var chimney := Vector2.ZERO


## The height of what stands at `xz`: the ground, or the deck where a road crosses a water (the
## ground there is the river bed); 0 on a flat layout.
func height_at(xz: Vector2) -> float:
	if terrain == null:
		return 0.0
	if not terrain.waters.is_empty() and _on_bridge(xz):
		return terrain.road_level_at(xz)
	return terrain.height_at(xz)


## Whether `xz` lies on a road, with its verge, over a water's channel (TerrainShape.GRID more,
## so the deck runs onto the bank).
func _on_bridge(xz: Vector2) -> bool:
	var water := {}
	for w: Dictionary in terrain.waters:
		if (w.box as Rect2).has_point(xz) and TerrainShape._distance_to_line(xz, w.points) < w.width / 2.0 + TerrainShape.GRID:
			water = w
			break
	if water.is_empty():
		return false
	for road: Dictionary in roads:
		if segment_rect(road, GroundBuilder.verge_width(road)).has_point(xz):
			return true
	return false


static func segment_rect(seg: Dictionary, grow: float = 0.0) -> Rect2:
	var half: float = seg.width / 2.0 + grow
	var r := Rect2(seg.from, Vector2.ZERO).expand(seg.to)
	return r.grow(half)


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
	for i in roads.size():
		if road_rect(i).grow(clearance).has_point(pos):
			return false
	for p: Rect2 in parking:
		if p.grow(clearance).has_point(pos):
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
		for r in roads.size():
			if f.rect.intersects(road_rect(r)):
				return "%s overlaps road %d (including %.0f m clearance): move it off the road" % [f.name, r, ROAD_CLEARANCE]
	for i in props.size():
		var p: Dictionary = props[i]
		for f: Dictionary in solid_footprints():
			if f.rect.has_point(p.pos):
				return "prop %d (%s) at %s is inside %s" % [i, p.kind, p.pos, f.name]
		for r in roads.size():
			if road_rect(r).has_point(p.pos):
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
	for road: Dictionary in roads:
		if segment_rect(road).has_point(pos):
			return false
	for rail: Dictionary in rails:
		if segment_rect({from = rail.from, to = rail.to, width = GroundBuilder.RAIL_BED.x}).has_point(pos):
			return false
	return true


func _on_road_or_lot(pos: Vector2) -> bool:
	for road: Dictionary in roads:
		if segment_rect(road).has_point(pos):
			return true
	for lot: Rect2 in parking:
		if lot.has_point(pos):
			return true
	return false
