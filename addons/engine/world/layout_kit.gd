class_name LayoutKit
extends RefCounted
## Helpers the district layouts share: placing props clear of everything, street lamps,
## fences along a line, and naming places.


## Free of buildings, roads, parking, paths, paved areas' edges and other props.
static func free_for_prop(l: EstateLayout, pos: Vector2, clearance: float) -> bool:
	if not l.is_point_free(pos, clearance):
		return false
	for path: Dictionary in l.paths:
		if EstateLayout.segment_rect(path, clearance).has_point(pos):
			return false
	for rail: Dictionary in l.rails:
		if EstateLayout.segment_rect({from = rail.from, to = rail.to, width = GroundBuilder.RAIL_BED.x}, clearance).has_point(pos):
			return false
	for p: Dictionary in l.props:
		if p.pos.distance_to(pos) < clearance + 1.5:
			return false
	return true


## Adds a prop when `pos` is free by `clearance`; returns whether it went in.
static func place(l: EstateLayout, kind: StringName, pos: Vector2, rot: float, clearance: float, seed := 0) -> bool:
	if not free_for_prop(l, pos, clearance):
		return false
	l.props.append({kind = kind, pos = pos, rot = rot, seed = seed})
	return true


## Street lamps of `kind` every `spacing` metres along roads `indices`, sides alternating,
## arms reaching over the carriageway. They stand towards the pavement's outer edge,
## clear of the line people walk along its middle.
static func add_lamps(l: EstateLayout, indices: Array, kind: StringName, spacing: float) -> void:
	for i: int in indices:
		var road: Dictionary = l.roads[i]
		var dir: Vector2 = (road.to - road.from).normalized()
		var length: float = road.from.distance_to(road.to)
		var d := spacing / 2.0
		var k := 0
		while d < length:
			var side := dir.orthogonal() * (1.0 if k % 2 == 0 else -1.0)
			var pos: Vector2 = road.from + dir * d + side * (road.width / 2.0 + 2.1)
			# The arm points along local -Z: turn it towards the road.
			place(l, kind, pos, atan2(side.x, side.y), 0.1)
			d += spacing
			k += 1


## Fence panels from `a` to `b`: chain-link (`concrete` false) or precast concrete.
## About `broken` of the panels are wrecked: chain-link sags, concrete panels are gone.
## The stretch within `gap` of `gate` (Vector2.INF for none) is left open.
static func add_fence(l: EstateLayout, a: Vector2, b: Vector2, concrete: bool, broken: float, gate := Vector2.INF, gap := 0.0) -> void:
	var length := a.distance_to(b)
	var dir := (b - a) / length
	var panels := maxi(1, roundi(length / PropBuilder.FENCE_PANEL))
	for i in panels:
		var at := a + dir * (length * (i + 0.5) / panels)
		if gate != Vector2.INF and at.distance_to(gate) < gap:
			continue
		var wrecked := posmod(hash(at), 1000) < broken * 1000.0
		if concrete and wrecked:
			continue
		var look := 1 if concrete else (2 if wrecked else 0)
		# A fence panel runs along its local X.
		l.props.append({kind = &"fence", pos = at, rot = -dir.angle(), seed = look})


## Names a place: `facing` is the yaw someone standing there looks along.
static func name_place(l: EstateLayout, name: StringName, pos: Vector3, facing: float) -> void:
	l.places[name] = {pos = pos, facing = facing}


## The yaw that looks along `dir` (XZ): yaw 0 looks towards -Z.
static func yaw_towards(dir: Vector2) -> float:
	return atan2(-dir.x, -dir.y)
