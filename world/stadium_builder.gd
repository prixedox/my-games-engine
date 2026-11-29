class_name StadiumBuilder
extends RefCounted
## A 1980s works football ground for a few thousand: a grass pitch with its markings and
## goals behind a low wall, a covered seated main stand on the back long side, open
## concrete terraces on the other three, four floodlight masts and a gate with ticket huts
## in the middle of the front wall. Spec: {kind = &"stadium", rect, front, seed}; the front
## is the street side with the gate (±X or ±Z). Anyone can walk in through the gate, along
## the walkway round the pitch wall, up the terraces and onto the pitch.

const KINDS: Array[StringName] = [&"stadium"]
## Smallest ground: a pitch of about 90 x 45 m inside the stands.
const MIN_SIZE := Vector2(120, 90)
const MAX_PITCH := Vector2(105, 68)
const WALL := Vector2(0.4, 3.0)
const TERRACE_STEPS := 10
const TERRACE_STEP := Vector2(0.8, 0.4)
const STAND_STEPS := 12
const STAND_STEP := Vector2(0.85, 0.45)
## How much of the pitch's length the main stand covers.
const STAND_SHARE := 0.6
const ROOF_HEIGHT := STAND_STEPS * STAND_STEP.y + 3.2
## Between the terraces' front and the pitch wall, and from that wall to the touchline.
const WALKWAY := 2.0
const PITCH_MARGIN := 2.5
const PITCH_WALL := 1.0
const GATE := 8.0
const HUT := Vector3(3.0, 2.6, 2.5)
const MAST_HEIGHT := 30.0
const LINE := 0.18
const GRASS := Color.WHITE
const GRASS_STRIPE := Color("c8d4bc")
const CONCRETE := Color("b4ada2")
## Club colours for the seats, the roof fascia and the gate: blue, red, green, claret.
const COLOURS: Array[Color] = [Color("2a4a8a"), Color("a02a2a"), Color("2a6a3a"), Color("6a2a3a")]
const LAMP := Color("fff4d8")
const LAMP_ENERGY := 3.0
## Floodlights and stands stay in sight further than ordinary buildings: they mark the ground from afar.
const RANGE := 600.0

static var _materials: Dictionary = {}
static var _meshes: Dictionary = {}


## "" when `spec` can be built, else what is wrong.
static func check(spec: Dictionary) -> String:
	if not spec.has("front") or not spec.front in [Vector2(0, 1), Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0)]:
		return "stadium needs `front`, the street side with the gate: one of (0, 1), (0, -1), (1, 0), (-1, 0)"
	var size := TownBuilder.row_size(spec)
	if size.x < MIN_SIZE.x or size.y < MIN_SIZE.y:
		return "stadium is %s along the front and back from it, expected at least %s" % [size, MIN_SIZE]
	return ""


static func build(spec: Dictionary) -> StaticBody3D:
	var err := check(spec)
	if err != "":
		push_error("StadiumBuilder.build: %s in %s" % [err, spec])
		return null
	var body := StaticBody3D.new()
	body.name = "Stadium"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var centre: Vector2 = spec.rect.get_center()
	body.position = Vector3(centre.x, 0, centre.y)
	body.rotation.y = TownBuilder.yaw_of(spec.front)
	MeshKit.add_mesh(body, "Mesh", mesh_for(spec), Vector3.ZERO)
	var plan := plan_of(TownBuilder.row_size(spec))
	for box: AABB in plan.boxes:
		MeshKit.add_box_shape(body, box.size, Vector3(box.get_center().x, box.position.y, box.get_center().z))
	for wedge: Dictionary in plan.terraces + [plan.stand]:
		body.add_child(_wedge_shape(wedge))
	material(&"lamp")
	MeshKit.show_within(body, RANGE)
	return body


## Where everything stands in the stadium's own frame (x along the front, +Z towards the
## street), from its size:
## - `pitch`: Rect2 of the playing area;
## - `terraces` and `stand`: {rect, out, steps, step}, stepped up towards `out`;
## - `walls` and `pitch_walls`: the outer wall and the low wall round the pitch, as AABBs;
## - `boxes`: every solid part as AABBs (those walls, the huts, the masts, the stand's shell).
static func plan_of(size: Vector2) -> Dictionary:
	var hx := size.x / 2.0
	var hz := size.y / 2.0
	var terrace_depth := TERRACE_STEPS * TERRACE_STEP.x
	var stand_depth := STAND_STEPS * STAND_STEP.x
	var inner := Rect2(-hx + WALL.x + terrace_depth, -hz + WALL.x + stand_depth, size.x - 2.0 * (WALL.x + terrace_depth), size.y - 2.0 * WALL.x - stand_depth - terrace_depth)
	var room := inner.grow(-WALKWAY - PITCH_MARGIN)
	var pitch_size := Vector2(minf(room.size.x, MAX_PITCH.x), minf(room.size.y, MAX_PITCH.y))
	var pitch := Rect2(room.get_center() - pitch_size / 2.0, pitch_size)
	var gap := GATE / 2.0 + HUT.x + 0.5
	var terraces: Array[Dictionary] = [
		{rect = Rect2(-hx + WALL.x, -hz + WALL.x, terrace_depth, size.y - 2.0 * WALL.x), out = Vector2.LEFT},
		{rect = Rect2(hx - WALL.x - terrace_depth, -hz + WALL.x, terrace_depth, size.y - 2.0 * WALL.x), out = Vector2.RIGHT},
		{rect = Rect2(inner.position.x, hz - WALL.x - terrace_depth, -gap - inner.position.x, terrace_depth), out = Vector2.DOWN},
		{rect = Rect2(gap, hz - WALL.x - terrace_depth, inner.end.x - gap, terrace_depth), out = Vector2.DOWN},
	]
	for t in terraces:
		t.steps = TERRACE_STEPS
		t.step = TERRACE_STEP
	var stand_len := pitch.size.x * STAND_SHARE
	var stand := {rect = Rect2(pitch.get_center().x - stand_len / 2.0, -hz + WALL.x, stand_len, stand_depth), out = Vector2.UP, steps = STAND_STEPS, step = STAND_STEP}
	# The outer wall, open for the gate in the middle of the front.
	var walls: Array[AABB] = [
		AABB(Vector3(-hx, 0, -hz), Vector3(size.x, WALL.y, WALL.x)),
		AABB(Vector3(-hx, 0, -hz), Vector3(WALL.x, WALL.y, size.y)),
		AABB(Vector3(hx - WALL.x, 0, -hz), Vector3(WALL.x, WALL.y, size.y)),
		AABB(Vector3(-hx, 0, hz - WALL.x), Vector3(hx - GATE / 2.0, WALL.y, WALL.x)),
		AABB(Vector3(GATE / 2.0, 0, hz - WALL.x), Vector3(hx - GATE / 2.0, WALL.y, WALL.x)),
	]
	# The pitch wall, open opposite the gate for the players' way on.
	var ring := pitch.grow(PITCH_MARGIN)
	var pitch_walls: Array[AABB] = [
		AABB(Vector3(ring.position.x, 0, ring.position.y), Vector3(ring.size.x, PITCH_WALL, 0.2)),
		AABB(Vector3(ring.position.x, 0, ring.position.y), Vector3(0.2, PITCH_WALL, ring.size.y)),
		AABB(Vector3(ring.end.x - 0.2, 0, ring.position.y), Vector3(0.2, PITCH_WALL, ring.size.y)),
		AABB(Vector3(ring.position.x, 0, ring.end.y - 0.2), Vector3(-2.0 - ring.position.x, PITCH_WALL, 0.2)),
		AABB(Vector3(2.0, 0, ring.end.y - 0.2), Vector3(ring.end.x - 2.0, PITCH_WALL, 0.2)),
	]
	var boxes: Array[AABB] = walls + pitch_walls
	# Ticket huts either side of the way in.
	for side: float in [-1.0, 1.0]:
		var x := side * (GATE / 2.0 + HUT.x / 2.0 + 0.3)
		boxes.append(AABB(Vector3(x - HUT.x / 2.0, 0, hz - WALL.x - HUT.z - 0.5), HUT))
	# The main stand's back wall, ends and roof, and its roof columns.
	var sr: Rect2 = stand.rect
	boxes.append(AABB(Vector3(sr.position.x, 0, sr.position.y), Vector3(sr.size.x, ROOF_HEIGHT, 0.4)))
	boxes.append(AABB(Vector3(sr.position.x - 0.4, 0, sr.position.y), Vector3(0.4, ROOF_HEIGHT, sr.size.y + 1.5)))
	boxes.append(AABB(Vector3(sr.end.x, 0, sr.position.y), Vector3(0.4, ROOF_HEIGHT, sr.size.y + 1.5)))
	boxes.append(AABB(Vector3(sr.position.x - 0.4, ROOF_HEIGHT, sr.position.y), Vector3(sr.size.x + 0.8, 0.3, sr.size.y + 1.5)))
	for x in _columns(sr):
		boxes.append(AABB(Vector3(x - 0.15, 0, sr.end.y + 1.0), Vector3(0.3, ROOF_HEIGHT, 0.3)))
	for at in masts(size):
		boxes.append(AABB(Vector3(at.x - 0.5, 0, at.y - 0.5), Vector3(1.0, MAST_HEIGHT, 1.0)))
	return {pitch = pitch, terraces = terraces, stand = stand, walls = walls, pitch_walls = pitch_walls, boxes = boxes}


## The floodlight masts, one on each corner of the terraces.
static func masts(size: Vector2) -> Array[Vector2]:
	var at := size / 2.0 - Vector2(3.0, 3.0)
	return [Vector2(-at.x, -at.y), Vector2(at.x, -at.y), Vector2(-at.x, at.y), Vector2(at.x, at.y)]


## Roof columns along the front of the main stand, about 15 m apart.
static func _columns(stand: Rect2) -> Array[float]:
	var n := maxi(int(stand.size.x / 15.0), 1)
	var out: Array[float] = []
	for i in n + 1:
		out.append(stand.position.x + stand.size.x * i / n)
	return out


## The mesh in the stadium's own frame, built once per spec and kept.
static func mesh_for(spec: Dictionary) -> ArrayMesh:
	var key := "%s:%s:%d" % [spec.rect, spec.front, spec.get("seed", 0)]
	if not _meshes.has(key):
		var size := TownBuilder.row_size(spec)
		var plan := plan_of(size)
		var colour: Color = COLOURS[posmod(spec.get("seed", 0), COLOURS.size())]
		var tools: Dictionary = {}
		_pitch(tools, plan.pitch)
		var concrete := TownBuilder.tool_for(tools, material(&"concrete"))
		for t: Dictionary in plan.terraces:
			_steps(concrete, t, CONCRETE, CONCRETE)
			_barriers(TownBuilder.tool_for(tools, material(&"steel")), t)
		_steps(concrete, plan.stand, CONCRETE, colour)
		_stand_shell(tools, plan.stand, colour)
		var brick := TownBuilder.tool_for(tools, material(&"brick"))
		for b: AABB in plan.walls:
			TownBuilder.grounded_box(brick, b.size, Vector3(b.get_center().x, 0, b.get_center().z), Color.WHITE)
		for b: AABB in plan.pitch_walls:
			TownBuilder.cbox(concrete, b.size, Vector3(b.get_center().x, 0, b.get_center().z), Color("d8d4cc"))
		_gate(tools, size, colour)
		for at in masts(size):
			_mast(tools, at, plan.pitch.get_center())
		_meshes[key] = TownBuilder.commit(tools)
	return _meshes[key]


## Mown grass in stripes across the length, white lines and two goals.
static func _pitch(tools: Dictionary, pitch: Rect2) -> void:
	var grass := TownBuilder.tool_for(tools, material(&"grass"))
	var stripes := 12
	var w := pitch.size.x / stripes
	for i in stripes:
		var x0 := pitch.position.x + i * w
		_flat(grass, Rect2(x0, pitch.position.y, w, pitch.size.y), 0.04, GRASS if i % 2 == 0 else GRASS_STRIPE)
	var paint := TownBuilder.tool_for(tools, material(&"paint"))
	var p := pitch.position
	var e := pitch.end
	var c := pitch.get_center()
	for seg: Array in [[p, Vector2(e.x, p.y)], [Vector2(e.x, p.y), e], [e, Vector2(p.x, e.y)], [Vector2(p.x, e.y), p], [Vector2(c.x, p.y), Vector2(c.x, e.y)]]:
		_line(paint, seg[0], seg[1])
	_ring(paint, c, 9.15)
	_flat(paint, Rect2(c - Vector2(0.15, 0.15), Vector2(0.3, 0.3)), 0.06, Color.WHITE)
	for side: float in [-1.0, 1.0]:
		var goal_x := c.x + side * pitch.size.x / 2.0
		for box: Vector2 in [Vector2(16.5, 40.3), Vector2(5.5, 18.3)]:
			var x1 := goal_x - side * box.x
			var a := Vector2(goal_x, c.y - box.y / 2.0)
			var b := Vector2(x1, c.y - box.y / 2.0)
			var d := Vector2(x1, c.y + box.y / 2.0)
			_line(paint, a, b)
			_line(paint, b, d)
			_line(paint, d, Vector2(goal_x, c.y + box.y / 2.0))
		var spot := Vector2(goal_x - side * 11.0, c.y)
		_flat(paint, Rect2(spot - Vector2(0.15, 0.15), Vector2(0.3, 0.3)), 0.06, Color.WHITE)
		_goal(paint, goal_x, c.y, side)


## Posts and crossbar on the goal line, and a frame back for the net.
static func _goal(st: MeshParts, x: float, z: float, side: float) -> void:
	var half := 7.32 / 2.0
	for dz: float in [-half, half]:
		TownBuilder.cbox(st, Vector3(0.12, 2.44, 0.12), Vector3(x, 0, z + dz), Color.WHITE)
		TownBuilder.cbox(st, Vector3(0.05, 2.0, 0.05), Vector3(x + side * 1.5, 0, z + dz), Color.WHITE)
	TownBuilder.cbox(st, Vector3(0.12, 0.12, 7.44), Vector3(x, 2.38, z), Color.WHITE)
	TownBuilder.cbox(st, Vector3(1.5, 0.05, 0.05), Vector3(x + side * 0.75, 2.4, z - half), Color.WHITE)
	TownBuilder.cbox(st, Vector3(1.5, 0.05, 0.05), Vector3(x + side * 0.75, 2.4, z + half), Color.WHITE)


## A horizontal rectangle facing up at height `y`.
static func _flat(st: MeshParts, r: Rect2, y: float, colour: Color) -> void:
	var a := Vector3(r.position.x, y, r.position.y)
	var b := Vector3(r.end.x, y, r.position.y)
	var c := Vector3(r.end.x, y, r.end.y)
	var d := Vector3(r.position.x, y, r.end.y)
	TownBuilder.quad(st, [a, b, c, d], Vector3.UP, [Vector2(a.x, a.z) / 4.0, Vector2(b.x, b.z) / 4.0, Vector2(c.x, c.z) / 4.0, Vector2(d.x, d.z) / 4.0], colour)


## A painted line from a to b lying on the grass.
static func _line(st: MeshParts, a: Vector2, b: Vector2) -> void:
	var side := (b - a).normalized().orthogonal() * LINE / 2.0
	var along := (b - a).normalized() * LINE / 2.0
	var c: Array[Vector2] = [a - along - side, b + along - side, b + along + side, a - along + side]
	# Clockwise seen from above (x right, z down), as TownBuilder.quad expects of a face towards +Y.
	if (c[1] - c[0]).cross(c[3] - c[0]) < 0.0:
		c.reverse()
	var pts: Array = c.map(func(v: Vector2) -> Vector3: return Vector3(v.x, 0.06, v.y))
	TownBuilder.quad(st, pts, Vector3.UP, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], Color.WHITE)


static func _ring(st: MeshParts, centre: Vector2, radius: float) -> void:
	var sides := 32
	for i in sides:
		_line(st, centre + Vector2.RIGHT.rotated(TAU * i / sides) * radius, centre + Vector2.RIGHT.rotated(TAU * (i + 1) / sides) * radius)


## Steps rising towards `t.out`, each a solid block from the ground; `top` colours the treads' seat
## rows on the stand (the same as `colour` on a terrace, which has no seats).
static func _steps(st: MeshParts, t: Dictionary, colour: Color, top: Color) -> void:
	var r: Rect2 = t.rect
	var out: Vector2 = t.out
	var step: Vector2 = t.step
	var steps: int = t.steps
	for k in steps:
		var height := (k + 1) * step.y
		var block := _strip(r, out, k * step.x, step.x)
		TownBuilder.cbox(st, Vector3(block.size.x, height, block.size.y), Vector3(block.get_center().x, 0, block.get_center().y), colour)
		if top != colour:
			# A seat row: a low coloured back along the rear of the tread.
			var row := _strip(r, out, (k + 1) * step.x - 0.15, 0.1)
			TownBuilder.cbox(st, Vector3(row.size.x, 0.4, row.size.y), Vector3(row.get_center().x, height, row.get_center().y), top)


## The band of `r` from `from` to `from + depth` metres in from its side facing away from `out`.
static func _strip(r: Rect2, out: Vector2, from: float, depth: float) -> Rect2:
	if out == Vector2.RIGHT:
		return Rect2(r.position.x + from, r.position.y, depth, r.size.y)
	if out == Vector2.LEFT:
		return Rect2(r.end.x - from - depth, r.position.y, depth, r.size.y)
	if out == Vector2.DOWN:
		return Rect2(r.position.x, r.position.y + from, r.size.x, depth)
	return Rect2(r.position.x, r.end.y - from - depth, r.size.x, depth)


## Steel crush barriers across every third step.
static func _barriers(st: MeshParts, t: Dictionary) -> void:
	var step: Vector2 = t.step
	for k in range(2, t.steps, 3):
		var row := _strip(t.rect, t.out, k * step.x + 0.1, 0.06)
		TownBuilder.cbox(st, Vector3(row.size.x, 0.06, row.size.y), Vector3(row.get_center().x, (k + 1) * step.y + 1.0, row.get_center().y), Color("6a6e6a"))


## The main stand's back wall, ends, flat roof on columns and a painted fascia.
static func _stand_shell(tools: Dictionary, stand: Dictionary, colour: Color) -> void:
	var r: Rect2 = stand.rect
	var brick := TownBuilder.tool_for(tools, material(&"brick"))
	TownBuilder.grounded_box(brick, Vector3(r.size.x, ROOF_HEIGHT, 0.4), Vector3(r.get_center().x, 0, r.position.y + 0.2), Color.WHITE)
	for x: float in [r.position.x - 0.2, r.end.x + 0.2]:
		TownBuilder.grounded_box(brick, Vector3(0.4, ROOF_HEIGHT, r.size.y + 1.5), Vector3(x, 0, r.get_center().y + 0.75), Color.WHITE)
	var steel := TownBuilder.tool_for(tools, material(&"steel"))
	TownBuilder.cbox(steel, Vector3(r.size.x + 0.8, 0.3, r.size.y + 1.5), Vector3(r.get_center().x, ROOF_HEIGHT, r.get_center().y + 0.75), Color("8a8c88"))
	TownBuilder.cbox(steel, Vector3(r.size.x + 0.8, 1.0, 0.1), Vector3(r.get_center().x, ROOF_HEIGHT - 0.6, r.end.y + 1.5), colour)
	for x in _columns(r):
		TownBuilder.cbox(steel, Vector3(0.3, ROOF_HEIGHT, 0.3), Vector3(x, 0, r.end.y + 1.15), Color("5a5e5c"))


## Brick pillars and a painted beam over the way in.
static func _gate(tools: Dictionary, size: Vector2, colour: Color) -> void:
	var z := size.y / 2.0 - WALL.x / 2.0
	var brick := TownBuilder.tool_for(tools, material(&"brick"))
	for side: float in [-1.0, 1.0]:
		TownBuilder.grounded_box(brick, Vector3(1.0, 4.4, 1.0), Vector3(side * (GATE / 2.0 + 0.5), 0, z), Color.WHITE)
		_hut(tools, Vector3(side * (GATE / 2.0 + HUT.x / 2.0 + 0.3), 0, size.y / 2.0 - WALL.x - HUT.z / 2.0 - 0.5), -side)
	TownBuilder.cbox(TownBuilder.tool_for(tools, material(&"steel")), Vector3(GATE + 2.0, 0.8, 0.5), Vector3(0, 3.6, z), colour)


## A ticket hut with its window towards the way in (`facing` along x).
static func _hut(tools: Dictionary, at: Vector3, facing: float) -> void:
	var wood := TownBuilder.tool_for(tools, TownBuilder.material(&"wood"))
	TownBuilder.cbox(wood, HUT, at, Color("6a5440"))
	TownBuilder.cbox(wood, Vector3(HUT.x + 0.4, 0.15, HUT.z + 0.4), at + Vector3(0, HUT.y, 0), Color("3a3430"))
	var glass := TownBuilder.tool_for(tools, TownBuilder.material(&"glass"))
	TownBuilder.cbox(glass, Vector3(0.06, 0.8, HUT.z * 0.6), at + Vector3(facing * (HUT.x / 2.0 + 0.02), 1.1, 0), Color("2a3238"))


## A mast of two tapering steps and a bank of lamps tipped down towards the centre spot.
static func _mast(tools: Dictionary, at: Vector2, aim: Vector2) -> void:
	var steel := TownBuilder.tool_for(tools, material(&"steel"))
	var grey := Color("7a7e7c")
	TownBuilder.cbox(steel, Vector3(1.0, MAST_HEIGHT * 0.5, 1.0), Vector3(at.x, 0, at.y), grey)
	TownBuilder.cbox(steel, Vector3(0.6, MAST_HEIGHT * 0.5, 0.6), Vector3(at.x, MAST_HEIGHT * 0.5, at.y), grey)
	var towards := (aim - at).normalized()
	var face := Vector3(towards.x, 0, towards.y).rotated(Vector3(towards.y, 0, -towards.x).normalized(), -0.35)
	var right := Vector3.UP.cross(face).normalized()
	var up := face.cross(right).normalized()
	var centre := Vector3(at.x, MAST_HEIGHT + 1.5, at.y) + face * 0.5
	var hw := right * 2.5
	var hh := up * 1.75
	var front := [centre - hw + hh, centre + hw + hh, centre + hw - hh, centre - hw - hh]
	var uv := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	TownBuilder.quad(TownBuilder.tool_for(tools, material(&"lamp")), front, face, uv, Color.WHITE)
	# Seen from behind, left and right swap.
	var back := front.map(func(v: Vector3) -> Vector3: return v - face * 0.3)
	TownBuilder.quad(steel, [back[1], back[0], back[3], back[2]], -face, uv, grey)


## The solid under a flight of steps, its top through the middle of each step so feet neither
## float nor sink by more than half a riser.
static func _wedge_shape(t: Dictionary) -> CollisionShape3D:
	var r: Rect2 = t.rect
	var out: Vector2 = t.out
	var step: Vector2 = t.step
	var depth: float = t.steps * step.x
	var height: float = t.steps * step.y
	# Profile as (distance in from the low side, height): starts half a tread in front of the first step.
	var profile: Array[Vector2] = [Vector2(-step.x / 2.0, 0), Vector2(depth - step.x / 2.0, height), Vector2(depth, height), Vector2(depth, 0)]
	var points := PackedVector3Array()
	var across := Vector2(-out.y, out.x)
	var start := r.get_center() - out * depth / 2.0
	var half := absf(across.dot(r.size)) / 2.0
	for p in profile:
		for s: float in [-1.0, 1.0]:
			var xz := start + out * p.x + across * s * half
			points.append(Vector3(xz.x, p.y, xz.y))
	var hull := ConvexPolygonShape3D.new()
	hull.points = points
	var shape := CollisionShape3D.new()
	shape.name = "Steps"
	shape.shape = hull
	return shape


static func material(kind: StringName) -> StandardMaterial3D:
	if not _materials.has(kind):
		var mat: StandardMaterial3D
		match kind:
			&"grass": mat = TexCache.material(&"grass", 0)
			&"concrete": mat = TexCache.material(&"concrete", 4)
			&"brick": mat = TexCache.material(&"brick", 2)
			&"lamp":
				mat = StandardMaterial3D.new()
				mat.albedo_color = LAMP
				mat.emission = LAMP
			_:
				# Paint and steel: colour rides on the vertices.
				mat = StandardMaterial3D.new()
				mat.vertex_color_use_as_albedo = true
				mat.roughness = 0.6 if kind == &"steel" else 0.9
		mat.vertex_color_is_srgb = true
		_materials[kind] = mat
	# Every call, as the night list is cleared when a new game builds its city.
	if kind == &"lamp":
		NightLights.register(_materials[kind], LAMP_ENERGY)
	return _materials[kind]
