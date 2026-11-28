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


static func build(layout: EstateLayout) -> Node3D:
	var ground := Node3D.new()
	ground.name = "Ground"
	var whole := Rect2(Vector2.ZERO, layout.size)
	_slab(ground, "Grass", whole, 0.0, 1.0, TexCache.material(&"grass", 0), Vector2(0.25, 0.25), true)
	var asphalt := TexCache.material(&"asphalt", 0)
	var pavement := TexCache.material(&"pavement", 0)
	Wetness.register(asphalt)
	Wetness.register(pavement)
	for i in layout.roads.size():
		var surface: StringName = layout.roads[i].get("surface", &"asphalt")
		_slab(ground, "Road%d" % i, EstateLayout.segment_rect(layout.roads[i]), ROAD_TOP, SLAB_DEPTH, surface_material(surface), surface_uv(surface), false)
		var pieces := pavement_rects(layout, i)
		for j in pieces.size():
			_slab(ground, "Pavement%d_%d" % [i, j], pieces[j], KERB_HEIGHT, SLAB_DEPTH, pavement, Vector2(0.5, 0.5), true)
	for i in layout.paths.size():
		_slab(ground, "Path%d" % i, EstateLayout.segment_rect(layout.paths[i]), PATH_TOP, SLAB_DEPTH, pavement, Vector2(0.5, 0.5), false)
	for i in layout.parking.size():
		_slab(ground, "Parking%d" % i, layout.parking[i], ROAD_TOP, SLAB_DEPTH, asphalt, Vector2(0.25, 0.25), false)
	for i in layout.areas.size():
		var area: Dictionary = layout.areas[i]
		_slab(ground, "Area%d" % i, area.rect, AREA_TOP, SLAB_DEPTH, surface_material(area.surface), surface_uv(area.surface), false)
	if not layout.tram_track.is_empty():
		_tram(ground, layout.tram_track)
	for i in layout.rails.size():
		_railway(ground, "Railway%d" % i, layout.rails[i])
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
	for road: Dictionary in layout.roads:
		if EstateLayout.segment_rect(road).has_point(at):
			return _footing_of(road.get("surface", &"asphalt"))
	# Pavements after every carriageway: at a junction one road's kerb strip covers the other's road.
	for road: Dictionary in layout.roads:
		if EstateLayout.segment_rect(road, PAVEMENT_WIDTH).has_point(at):
			return &"pavement"
	for lot: Rect2 in layout.parking:
		if lot.has_point(at):
			return &"asphalt"
	for path: Dictionary in layout.paths:
		if EstateLayout.segment_rect(path).has_point(at):
			return &"pavement"
	for area: Dictionary in layout.areas:
		if (area.rect as Rect2).has_point(at):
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
static func pavement_rects(layout: EstateLayout, i: int) -> Array[Rect2]:
	var road: Dictionary = layout.roads[i]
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
		for k in layout.roads.size():
			if k == i:
				continue
			var cut := EstateLayout.segment_rect(layout.roads[k], 0.0 if along_x else PAVEMENT_WIDTH)
			var next: Array[Rect2] = []
			for p in pieces:
				next.append_array(_subtract_along(p, cut, along_x))
			pieces = next
		out.append_array(pieces)
	return out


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


static var _beds: Dictionary = {}


## Ballast with sleepers across the track: rail_bed seed 1 is seed 0 turned a quarter,
## for track along Z.
static func _bed_material(along_x: bool) -> StandardMaterial3D:
	if not _beds.has(along_x):
		_beds[along_x] = TexCache.material(&"rail_bed", 0 if along_x else 1)
	return _beds[along_x]
