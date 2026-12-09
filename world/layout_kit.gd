class_name LayoutKit
extends RefCounted
## Helpers the district layouts share: placing props clear of everything, street lamps,
## fences along a line, and naming places.


## Free of buildings, roads, parking, paths, paved areas' edges and other props.
static func free_for_prop(l: EstateLayout, pos: Vector2, clearance: float) -> bool:
	if not l.is_point_free(pos, clearance):
		return false
	for p in l.near(&"paths", pos, clearance):
		if EstateLayout.on_segment(l.paths[p], pos, clearance):
			return false
	for r in l.near(&"rails", pos, clearance):
		var rail: Dictionary = l.rails[r]
		if EstateLayout.on_segment({from = rail.from, to = rail.to, width = GroundBuilder.RAIL_BED.x}, pos, clearance):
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


## Wear on the asphalt roads for GroundDetail to draw: oil dripped along the lanes, cracks and patched
## potholes, about `per_100m` decals for each 100 m of road, the same for the same `seed`.
static func scatter_road_wear(l: EstateLayout, seed: int, per_100m := 6.0) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for road: Dictionary in l.roads:
		if road.get("surface", &"asphalt") != &"asphalt":
			continue
		var dir: Vector2 = (road.to - road.from).normalized()
		var right := LaneGraph.right_of(dir)
		var length: float = road.from.distance_to(road.to)
		var half: float = road.width / 2.0
		for k in roundi(length / 100.0 * per_100m):
			var roll := rng.randf()
			var kind: StringName = &"oil" if roll < 0.5 else (&"crack" if roll < 0.8 else &"patch")
			# Oil drips where engines idle, in the middle of a lane; cracks and patches anywhere.
			var side := rng.randf_range(-1.0, 1.0)
			var across: float = signf(side) * half / 2.0 + rng.randf_range(-0.4, 0.4) if kind == &"oil" else side * (half - 1.0)
			var size: Vector2 = {&"oil": Vector2(rng.randf_range(0.7, 1.4), rng.randf_range(1.0, 2.2)), &"crack": Vector2(rng.randf_range(0.6, 1.2), rng.randf_range(1.5, 3.0)),
				&"patch": Vector2(rng.randf_range(1.2, 2.4), rng.randf_range(1.2, 3.0))}[kind]
			var at: Vector2 = road.from + dir * rng.randf_range(0.0, length) + right * across
			l.decals.append({kind = kind, pos = at, rot = atan2(-dir.x, -dir.y) + rng.randf_range(-0.3, 0.3), size = size, seed = rng.randi()})
