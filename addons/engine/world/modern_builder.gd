class_name ModernBuilder
extends RefCounted
## Today's city buildings, each one body with one mesh (a surface per shared material), built
## in its own frame with the street side at +Z like TownBuilder's rows. A spec is
## {kind: one of KINDS, rect: Rect2, front: Vector2 (unit, ±X or ±Z: the street side), seed: int};
## a &"modern_block" also has `floors` (MIN_FLOORS..MAX_FLOORS), an &"office_tower" `floors`
## (TOWER_MIN_FLOORS..TOWER_MAX_FLOORS).
##
## modern_block: a perimeter block round a courtyard. Rendered facades in muted paints, glass
##   balcony fronts, shops with signs and awnings all round the ground floor, and a gateway
##   through the front wing into the courtyard.
## office_tower: a solid downtown tower: rendered floors in cool greys between vertical fins,
##   shops round the ground floor, a parapet and plant room on the roof.
## house, semi_house: a suburban two-storey house (semi_house: a mirrored pair sharing a party wall)
##   under a gable roof, set back behind a front garden with a path to each door, its plot fenced
##   all round with a gate in the front fence.
## motel: two storeys of numbered rooms, an open walkway along the upper floor, stairs at the right.
## car_wash: open drive-in bays under a canopy, an office at the left end.
## workshop: a hollow shed a car drives into through a 4 m roller door (see set_roller_door).
## scrapyard: a chain-link yard with stacked wrecks, an office cabin and a gate in the front fence.
## car_dealer: a glass showroom; its lot is the layout's own parking and parked cars.
##
## People can walk in every one of them but the motel's rooms and the block's wings: see solid_rects.

const KINDS: Array[StringName] = [&"modern_block", &"office_tower", &"house", &"semi_house", &"motel", &"car_wash", &"workshop", &"scrapyard", &"car_dealer"]
const MIN_FLOORS := 3
const MAX_FLOORS := 8
const TOWER_MIN_FLOORS := 9
const TOWER_MAX_FLOORS := 20
## Office tower render: cool greys and blue greys, darker than the residential paints.
## The lift and plant room on a tower's roof, counted in its height.
const TOWER_PLANT := 3.0
const TOWER_PAINTS: Array[Color] = [Color("9aa2a8"), Color("7f8a92"), Color("aeb2b0"), Color("8c96a4"), Color("6e7880")]
const BAY := 3.2
const GROUND_FLOOR := 4.2
const FLOOR := 3.0
## How deep each of a perimeter block's wings is, from street to courtyard.
const WING := 12.0
## The block's gateway into its courtyard.
const GATE := Vector2(4.0, 3.6)
## Smallest side of a perimeter block: two wings and a courtyard worth the name.
const MIN_BLOCK := WING * 2.0 + 8.0
## Muted render: sand, warm grey, sage, peach, blue grey, off white, terracotta, olive grey.
const PAINTS: Array[Color] = [
	Color("d9cfc0"), Color("c9c4bc"), Color("b8c4bc"), Color("dcc4ac"), Color("aab4bf"), Color("e4e0d6"),
	Color("c4a594"), Color("a3aa9c"),
]
const AWNINGS: Array[Color] = [Color("2f4a5c"), Color("6a2a2a"), Color("3d5a3d"), Color("4a4a50"), Color("8a6a3a")]
const FRAME := Color("34373b")
const GLASS := Color("1e2830")
## The warm light of a lit shop seen through its glass at night.
const SHOP_LIGHT := Color("ffd9a0")
const CLEAR_GLASS := Color(0.55, 0.68, 0.72, 0.35)
const ROOF := Color("8a8c8c")
## The workshop's roller door: the opening a car drives through.
const ROLLER_DOOR := Vector2(4.0, 3.8)
const MOTEL_ROOM := 4.0
const MOTEL_WALKWAY := 2.2
const MOTEL_STAIR := 2.2
## The motel's stairs run this far back from the walkway.
const MOTEL_STAIR_RUN := 4.0
const WASH_BAY := 4.5
const WASH_OFFICE := 4.0
const YARD_GATE := 6.0
## A suburban house: its front garden, depth, gap to the plot's sides, widest unit, eaves, roof pitch
## (rise over depth), and the garden fence's height and gate.
const GARDEN_FRONT := 5.0
const HOUSE_DEPTH := 9.0
const HOUSE_SIDE_GAP := 2.0
const HOUSE_MAX_WIDTH := 10.0
const HOUSE_EAVES := 6.0
const HOUSE_PITCH := 0.35
const GARDEN_FENCE := 1.0
const GARDEN_GATE := 1.2
const FENCE_HEIGHT := 2.2
## Smallest footprint of each kind, along the street x back from it.
const MIN_SIZE := {
	&"motel": Vector2(MOTEL_ROOM * 2.0 + MOTEL_STAIR, MOTEL_WALKWAY + MOTEL_STAIR_RUN + 2.0),
	&"car_wash": Vector2(WASH_OFFICE + WASH_BAY, 7.0),
	&"workshop": Vector2(9.0, 8.0),
	&"scrapyard": Vector2(16.0, 16.0),
	&"car_dealer": Vector2(12.0, 10.0),
	&"office_tower": Vector2(16.0, 16.0),
	&"house": Vector2(11.0, GARDEN_FRONT + HOUSE_DEPTH + 3.0),
	&"semi_house": Vector2(16.0, GARDEN_FRONT + HOUSE_DEPTH + 3.0),
}
const HEIGHTS := {&"house": HOUSE_EAVES + HOUSE_DEPTH * HOUSE_PITCH, &"semi_house": HOUSE_EAVES + HOUSE_DEPTH * HOUSE_PITCH, &"motel": 6.3, &"car_wash": 4.5, &"workshop": 5.0, &"scrapyard": FENCE_HEIGHT, &"car_dealer": 5.0}

static var _meshes: Dictionary = {}
static var _materials: Dictionary = {}


## "" when `spec` can be built, else what is wrong with it.
static func check(spec: Dictionary) -> String:
	if not spec.kind in KINDS:
		return "unknown modern kind '%s', expected one of %s" % [spec.kind, KINDS]
	if not spec.has("front") or not spec.front in [Vector2(0, 1), Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0)]:
		return "%s needs `front`, the street side: one of (0, 1), (0, -1), (1, 0), (-1, 0)" % spec.kind
	var size := TownBuilder.row_size(spec)
	if spec.kind == &"modern_block":
		var floors: int = spec.get("floors", 0)
		if floors < MIN_FLOORS or floors > MAX_FLOORS:
			return "modern_block has %d floors, expected %d..%d" % [floors, MIN_FLOORS, MAX_FLOORS]
		if minf(size.x, size.y) < MIN_BLOCK:
			return "modern_block is %s, expected at least %.0f m each way for its wings and courtyard" % [size, MIN_BLOCK]
		return ""
	if spec.kind == &"office_tower":
		var floors: int = spec.get("floors", 0)
		if floors < TOWER_MIN_FLOORS or floors > TOWER_MAX_FLOORS:
			return "office_tower has %d floors, expected %d..%d" % [floors, TOWER_MIN_FLOORS, TOWER_MAX_FLOORS]
	var least: Vector2 = MIN_SIZE[spec.kind]
	if size.x < least.x or size.y < least.y:
		return "%s is %s along x back from the street, expected at least %s" % [spec.kind, size, least]
	return ""


## Where the block's gateway is along its front, as local x: in the middle of the middle shop unit.
static func gate_x(size: Vector2) -> float:
	var units := maxi(int(maxf(roundf(size.x / BAY), 2.0)) / 2, 1)
	var unit := size.x / units
	return (units / 2 + 0.5) * unit - size.x / 2.0


## How tall `spec` stands, roof included.
static func height_of(spec: Dictionary) -> float:
	if spec.kind == &"modern_block":
		return GROUND_FLOOR + (spec.floors - 1) * FLOOR
	if spec.kind == &"office_tower":
		return GROUND_FLOOR + (spec.floors - 1) * FLOOR + TOWER_PLANT
	return HEIGHTS[spec.kind]


## Where people cannot stand inside `spec`'s rect, in layout coordinates: the block's wings and
## the motel's rooms. Everything else in these buildings is walkable floor, yard or forecourt.
static func solid_rects(spec: Dictionary) -> Array[Rect2]:
	var size := TownBuilder.row_size(spec)
	var hx := size.x / 2.0
	var hz := size.y / 2.0
	var local: Array[Rect2] = []
	match spec.kind:
		&"modern_block":
			local = [
				Rect2(-hx, hz - WING, size.x, WING), Rect2(-hx, -hz, size.x, WING),
				Rect2(-hx, -hz + WING, WING, size.y - WING * 2.0), Rect2(hx - WING, -hz + WING, WING, size.y - WING * 2.0),
			]
		&"office_tower":
			local = [Rect2(-hx, -hz, size.x, size.y)]
		&"house", &"semi_house":
			local = [_house_rect(spec, size)]
		&"motel":
			local = [Rect2(-hx, -hz, size.x - MOTEL_STAIR, size.y - MOTEL_WALKWAY)]
	var out: Array[Rect2] = []
	for r: Rect2 in local:
		out.append(_to_layout(spec, r))
	return out


## `local` (x along the street, y as local Z) turned into layout coordinates.
static func _to_layout(spec: Dictionary, local: Rect2) -> Rect2:
	var yaw := TownBuilder.yaw_of(spec.front)
	var centre: Vector2 = spec.rect.get_center()
	var out := Rect2()
	for k in 4:
		var c := local.position + local.size * Vector2(k % 2, k / 2)
		var turned := Vector3(c.x, 0, c.y).rotated(Vector3.UP, yaw)
		var at := centre + Vector2(turned.x, turned.z)
		out = Rect2(at, Vector2.ZERO) if k == 0 else out.expand(at)
	return out


static func build(spec: Dictionary) -> StaticBody3D:
	var err := check(spec)
	if err != "":
		push_error("ModernBuilder.build: %s in %s" % [err, spec])
		return null
	var body := StaticBody3D.new()
	body.name = String(spec.kind).to_pascal_case()
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var centre: Vector2 = spec.rect.get_center()
	body.position = Vector3(centre.x, 0, centre.y)
	body.rotation.y = TownBuilder.yaw_of(spec.front)
	MeshKit.add_mesh(body, "Mesh", mesh_for(spec), Vector3.ZERO)
	var size := TownBuilder.row_size(spec)
	for box: AABB in _colliders(spec, size):
		MeshKit.add_box_shape(body, box.size, Vector3(box.get_center().x, box.position.y, box.get_center().z))
	if spec.kind in [&"workshop", &"car_wash"]:
		BuildingBuilder.add_graffiti(body, yard_graffiti(spec, size))
	if spec.kind == &"workshop":
		body.add_child(_roller_door(size))
	if spec.kind == &"motel":
		body.add_child(_stair_ramp(size))
	MeshKit.show_within(body, BuildingBuilder.DETAIL_RANGE)
	return body


## One or two tags sprayed low on a workshop's or car wash's side and back walls (BuildingBuilder.add_graffiti's
## spots), never on the street front.
static func yard_graffiti(spec: Dictionary, size: Vector2) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([spec.seed, &"yard_graffiti"])
	var hx := size.x / 2.0
	var hz := size.y / 2.0
	# The walls as [outward normal, the length along it, the centre of its outer face].
	var walls := [[Vector3.LEFT, size.y, Vector3(-hx, 0, 0)], [Vector3.RIGHT, size.y, Vector3(hx, 0, 0)], [Vector3.FORWARD, size.x, Vector3(0, 0, -hz)]]
	var out: Array[Dictionary] = []
	for k in rng.randi_range(1, 2):
		var wall: Array = walls[rng.randi() % walls.size()]
		var width := minf(rng.randf_range(1.8, 3.0), wall[1] - 1.0)
		var along := rng.randf_range(-(wall[1] - width) / 2.0, (wall[1] - width) / 2.0)
		var normal: Vector3 = wall[0]
		var centre: Vector3 = wall[2] + normal * 0.03 + Vector3.UP.cross(normal) * along + Vector3.UP * (0.5 + width / 4.0)
		out.append({centre = centre, normal = normal, width = width, tag = rng.randi() % (TexGen.GRAFFITI_COLUMNS * TexGen.GRAFFITI_ROWS)})
	return out


## Opens (rolls up) or shuts a workshop's roller door; a car fits through when open.
static func set_roller_door(workshop: Node3D, open: bool) -> void:
	var door: StaticBody3D = workshop.get_node("RollerDoor")
	(door.get_node("Mesh") as Node3D).visible = not open
	(door.get_node("Shape") as CollisionShape3D).disabled = open


static func is_roller_door_open(workshop: Node3D) -> bool:
	return (workshop.get_node("RollerDoor/Shape") as CollisionShape3D).disabled


## The building's mesh in its own frame, built once per spec and kept, as TownBuilder.row_mesh:
## WorldBuilder builds them while the city loads so streaming only reuses them.
static func mesh_for(spec: Dictionary) -> ArrayMesh:
	var key := "%s:%s:%s:%d:%d" % [spec.kind, spec.rect, spec.front, spec.seed, spec.get("floors", 0)]
	if not _meshes.has(key):
		var tools: Dictionary = {}
		var size := TownBuilder.row_size(spec)
		match spec.kind:
			&"modern_block": _block(tools, spec, size)
			&"office_tower": _tower(tools, spec, size)
			&"house", &"semi_house": _house(tools, spec, size)
			&"motel": _motel(tools, spec, size)
			&"car_wash": _car_wash(tools, spec, size)
			&"workshop": _workshop(tools, spec, size)
			&"scrapyard": _scrapyard(tools, spec, size)
			&"car_dealer": _car_dealer(tools, spec, size)
		_meshes[key] = TownBuilder.commit(tools)
	return _meshes[key]


static func paint_of(seed: int, k := 0) -> Color:
	return PAINTS[posmod(hash([seed, k]), PAINTS.size())]


static func tower_paint(seed: int) -> Color:
	return TOWER_PAINTS[posmod(seed, TOWER_PAINTS.size())]


# --- One face of a building: `p0` its bottom left corner seen from outside, `right` along it,
# `normal` out of it, all horizontal and axis-aligned.

## A box `along` x `up` x `out` (sizes along the face, up, and out of it) with its base at `along_at`
## along the face, `y` up, and its back `out_at` out from the face.
static func _face_box(st: MeshParts, p0: Vector3, right: Vector3, normal: Vector3, along_at: float, along: float, y: float, up: float, out_at: float, out: float, colour: Color) -> void:
	var size := right.abs() * along + normal.abs() * out + Vector3(0, up, 0)
	var pos := p0 + right * (along_at + along / 2.0) + normal * (out_at + out / 2.0) + Vector3(0, y, 0)
	TownBuilder.cbox(st, size, pos, colour)


## A flat quad on the face from `a0` to `a1` along it and `y0` to `y1` up, `out` in front of it.
static func _face_quad(st: MeshParts, p0: Vector3, right: Vector3, normal: Vector3, a0: float, a1: float, y0: float, y1: float, out: float, uv: Array, colour: Color, uv2: Array = []) -> void:
	var o := p0 + normal * out
	TownBuilder.quad(st, [o + right * a0 + Vector3.UP * y1, o + right * a1 + Vector3.UP * y1, o + right * a1 + Vector3.UP * y0, o + right * a0 + Vector3.UP * y0],
		normal, uv, colour, uv2)


## Rendered upper floors from `y0` to `y1` over `bays` bays of the facade texture, lit at night.
static func _render(tools: Dictionary, p0: Vector3, right: Vector3, normal: Vector3, a0: float, a1: float, bays: float, y0: float, y1: float, paint: Color, seed: int) -> void:
	var u := bays / 2.0
	var v := (y1 - y0) / FLOOR / 2.0
	var lit := Vector2(posmod(seed, TexGen.LIT_CELLS), posmod(seed / 7, TexGen.LIT_CELLS))
	_face_quad(tool_for(tools, &"facade"), p0, right, normal, a0, a1, y0, y1, 0.0,
		[Vector2(0, 0), Vector2(u, 0), Vector2(u, v), Vector2(0, v)], paint,
		[lit / TexGen.LIT_CELLS, (lit + Vector2(u * 2.0, 0)) / TexGen.LIT_CELLS, (lit + Vector2(u * 2.0, v * 2.0)) / TexGen.LIT_CELLS, (lit + Vector2(0, v * 2.0)) / TexGen.LIT_CELLS])


## A board with sign `row` of TexGen.MODERN_SIGNS, `width` wide, its middle at `mid` along the face.
static func _sign(tools: Dictionary, p0: Vector3, right: Vector3, normal: Vector3, mid: float, y: float, width: float, out: float, row: int, neon := false) -> void:
	var h := width / 8.0
	var rows := float(TexGen.MODERN_SIGNS.size())
	var v0 := row / rows
	var v1 := (row + 1) / rows
	_face_quad(tool_for(tools, &"neon" if neon else &"signs"), p0, right, normal, mid - width / 2.0, mid + width / 2.0, y, y + h, out,
		[Vector2(0, v0), Vector2(1, v0), Vector2(1, v1), Vector2(0, v1)], Color.WHITE)


## A shop awning out over the pavement: a sloping canvas and its valance, seen from above and below.
static func _awning(tools: Dictionary, p0: Vector3, right: Vector3, normal: Vector3, a0: float, a1: float, colour: Color) -> void:
	var st := tool_for(tools, &"trim")
	var top := 3.3
	var low := 2.75
	var reach := 1.4
	var back := [p0 + right * a0 + Vector3.UP * top, p0 + right * a1 + Vector3.UP * top]
	var front := [p0 + right * a0 + normal * reach + Vector3.UP * low, p0 + right * a1 + normal * reach + Vector3.UP * low]
	var up := (normal * (top - low) + Vector3.UP * reach).normalized()
	var flat := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	TownBuilder.quad(st, [back[0], back[1], front[1], front[0]], up, flat, colour)
	TownBuilder.quad(st, [front[0], front[1], back[1], back[0]], -up, flat, colour.darkened(0.3))
	_face_quad(st, p0, right, normal, a0, a1, low - 0.25, low, reach, flat, colour.darkened(0.1))
	_face_quad(st, p0 + normal * (reach * 2.0), -right, -normal, -a1, -a0, low - 0.25, low, reach, flat, colour.darkened(0.4))


## A glass balustrade along the face, `out` in front of it: a pane seen from both sides and a rail.
static func _glass_front(tools: Dictionary, p0: Vector3, right: Vector3, normal: Vector3, a0: float, a1: float, y: float, out: float) -> void:
	var flat := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	var clear := tool_for(tools, &"clear_glass")
	_face_quad(clear, p0, right, normal, a0, a1, y, y + 1.0, out, flat, CLEAR_GLASS)
	_face_quad(clear, p0 + normal * (out * 2.0), -right, -normal, -a1, -a0, y, y + 1.0, out, flat, CLEAR_GLASS)
	_face_box(tool_for(tools, &"trim"), p0, right, normal, a0, a1 - a0, y + 1.0, 0.05, out - 0.03, 0.06, FRAME)


# --- modern_block

static func _block(tools: Dictionary, spec: Dictionary, size: Vector2) -> void:
	var hx := size.x / 2.0
	var hz := size.y / 2.0
	var height := height_of(spec)
	var gate_at := gate_x(size) + hx
	# Outside faces, then the courtyard's: [p0, right, normal, length].
	var outer := [
		[Vector3(-hx, 0, hz), Vector3.RIGHT, Vector3.BACK, size.x], [Vector3(hx, 0, hz), Vector3.FORWARD, Vector3.RIGHT, size.y],
		[Vector3(hx, 0, -hz), Vector3.LEFT, Vector3.FORWARD, size.x], [Vector3(-hx, 0, -hz), Vector3.BACK, Vector3.LEFT, size.y],
	]
	var cx := hx - WING
	var cz := hz - WING
	var inner := [
		[Vector3(cx, 0, cz), Vector3.LEFT, Vector3.FORWARD, cx * 2.0], [Vector3(-cx, 0, -cz), Vector3.RIGHT, Vector3.BACK, cx * 2.0],
		[Vector3(cx, 0, -cz), Vector3.BACK, Vector3.LEFT, cz * 2.0], [Vector3(-cx, 0, cz), Vector3.FORWARD, Vector3.RIGHT, cz * 2.0],
	]
	for f in 4:
		var face: Array = outer[f]
		_outer_face(tools, spec, face[0], face[1], face[2], face[3], height, f, gate_at if f == 0 else -1.0)
	for f in 4:
		var face: Array = inner[f]
		var bays := maxf(roundf(face[3] / BAY), 1.0)
		_render(tools, face[0], face[1], face[2], 0.0, face[3], bays, 0.0, height, paint_of(spec.seed, 10), hash([spec.seed, 20 + f]))
	_gateway(tools, spec, Vector3(-hx, 0, hz), gate_at)
	_block_roof(tools, size, height)


## One outside face: rendered floors in a run of paints, balconies, and the ground floor's shops.
static func _outer_face(tools: Dictionary, spec: Dictionary, p0: Vector3, right: Vector3, normal: Vector3, length: float, height: float, face: int, gate_at: float) -> void:
	var bays := int(maxf(roundf(length / BAY), 2.0))
	var bay := length / bays
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([spec.seed, face])
	# The face in sections of a few bays, each its own paint, as infill blocks are done.
	var b := 0
	var section := 0
	while b < bays:
		var run := mini(rng.randi_range(3, 6), bays - b)
		if bays - b - run == 1:
			run += 1
		var paint := paint_of(spec.seed, face * 16 + section)
		_render(tools, p0, right, normal, b * bay, (b + run) * bay, run, GROUND_FLOOR, height, paint, hash([spec.seed, face, section]))
		# A recessed cornice line where the paint changes, so the sections read as separate houses.
		_face_box(tool_for(tools, &"trim"), p0, right, normal, b * bay, 0.12, GROUND_FLOOR, height - GROUND_FLOOR, 0.0, 0.08, paint.darkened(0.15))
		b += run
		section += 1
	var trim := tool_for(tools, &"trim")
	# Balconies in columns, every floor above the shops.
	for k in bays:
		if posmod(k + face, 3) != 1:
			continue
		for fl in range(1, int(spec.floors)):
			var y := GROUND_FLOOR + (fl - 1) * FLOOR
			_face_box(trim, p0, right, normal, k * bay + 0.2, bay - 0.4, y - 0.15, 0.15, 0.0, 1.3, Color("d8d6d0"))
			_glass_front(tools, p0, right, normal, k * bay + 0.25, (k + 1) * bay - 0.25, y, 1.25)
	_shopfronts(tools, spec, p0, right, normal, length, bays, face, gate_at)


## The ground floor along a face of `bays` bays: a dark band of shopfronts two bays wide, one sign
## and awning each, and the gateway's unit where `gate_at` (local x, or negative for none) falls.
static func _shopfronts(tools: Dictionary, spec: Dictionary, p0: Vector3, right: Vector3, normal: Vector3, length: float, bays: int, face: int, gate_at: float) -> void:
	_face_box(tool_for(tools, &"trim"), p0, right, normal, 0.0, length, GROUND_FLOOR - 0.35, 0.35, 0.0, 0.25, Color("dedad2"))
	var units := maxi(bays / 2, 1)
	var unit := length / units
	for u in units:
		var a0 := u * unit
		var a1 := a0 + unit
		if gate_at >= 0.0 and a0 <= gate_at and gate_at < a1:
			_gate_unit(tools, p0, right, normal, a0, a1, gate_at)
			continue
		_shop(tools, spec, p0, right, normal, a0, a1, hash([spec.seed, face, u]))


static func _shop(tools: Dictionary, spec: Dictionary, p0: Vector3, right: Vector3, normal: Vector3, a0: float, a1: float, seed: int) -> void:
	var frame := tool_for(tools, &"trim")
	var flat := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	_face_quad(frame, p0, right, normal, a0, a1, 0.0, GROUND_FLOOR - 0.35, 0.0, flat, FRAME)
	_face_box(tool_for(tools, &"shop_window"), p0, right, normal, a0 + 0.35, a1 - a0 - 0.7, 0.35, 2.85, 0.0, 0.06, GLASS)
	# Mullions, and the door in the right-hand pane.
	for m in 3:
		_face_box(frame, p0, right, normal, a0 + 0.35 + (a1 - a0 - 0.7) * m / 2.0 - 0.04, 0.08, 0.35, 2.85, 0.0, 0.09, FRAME)
	_face_box(frame, p0, right, normal, a1 - 1.75, 1.1, 0.0, 2.4, 0.0, 0.1, Color("2a2c2e"))
	var row := posmod(seed, TexGen.MODERN_SHOP_SIGNS)
	var width := minf(a1 - a0 - 1.0, 4.4)
	# Lit after dark, like the windows under it.
	_sign(tools, p0, right, normal, (a0 + a1) / 2.0, GROUND_FLOOR - 0.35 - width / 8.0 - 0.1, width, 0.08, row, true)
	if posmod(seed / 3, 3) != 0:
		_awning(tools, p0, right, normal, a0 + 0.3, a1 - 0.3, AWNINGS[posmod(seed / 9, AWNINGS.size())])


## The shop unit holding the gateway: dark walls either side of the opening and over it.
static func _gate_unit(tools: Dictionary, p0: Vector3, right: Vector3, normal: Vector3, a0: float, a1: float, gate_at: float) -> void:
	var flat := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	var st := tool_for(tools, &"trim")
	var g0 := gate_at - GATE.x / 2.0
	var g1 := gate_at + GATE.x / 2.0
	_face_quad(st, p0, right, normal, a0, g0, 0.0, GROUND_FLOOR - 0.35, 0.0, flat, FRAME)
	_face_quad(st, p0, right, normal, g1, a1, 0.0, GROUND_FLOOR - 0.35, 0.0, flat, FRAME)
	_face_quad(st, p0, right, normal, g0, g1, GATE.y, GROUND_FLOOR - 0.35, 0.0, flat, FRAME)


## The passage through the front wing: its walls and ceiling, and the iron gates folded back.
static func _gateway(tools: Dictionary, spec: Dictionary, p0: Vector3, gate_at: float) -> void:
	var st := tool_for(tools, &"trim")
	var flat := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	var x0 := p0.x + gate_at - GATE.x / 2.0
	var x1 := p0.x + gate_at + GATE.x / 2.0
	var z0 := p0.z
	var z1 := p0.z - WING
	var wall := paint_of(spec.seed, 10).darkened(0.1)
	TownBuilder.quad(st, [Vector3(x0, GATE.y, z0), Vector3(x0, GATE.y, z1), Vector3(x0, 0, z1), Vector3(x0, 0, z0)], Vector3.RIGHT, flat, wall)
	TownBuilder.quad(st, [Vector3(x1, GATE.y, z1), Vector3(x1, GATE.y, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1)], Vector3.LEFT, flat, wall)
	TownBuilder.quad(st, [Vector3(x0, GATE.y, z1), Vector3(x1, GATE.y, z1), Vector3(x1, GATE.y, z0), Vector3(x0, GATE.y, z0)], Vector3.DOWN, flat, wall.darkened(0.2))
	for x: float in [x0 + 0.04, x1 - 0.1]:
		TownBuilder.cbox(st, Vector3(0.06, GATE.y - 0.3, GATE.x / 2.0), Vector3(x + 0.03, 0.05, z0 - 0.4 - GATE.x / 4.0), Color("26282a"))


static func _block_roof(tools: Dictionary, size: Vector2, height: float) -> void:
	var hx := size.x / 2.0
	var hz := size.y / 2.0
	var roof := tool_for(tools, &"roof")
	var cx := hx - WING
	var cz := hz - WING
	for r: Rect2 in [Rect2(-hx, cz, size.x, WING), Rect2(-hx, -hz, size.x, WING), Rect2(-hx, -cz, WING, cz * 2.0), Rect2(cx, -cz, WING, cz * 2.0)]:
		var y := height
		TownBuilder.quad(roof, [Vector3(r.position.x, y, r.position.y), Vector3(r.end.x, y, r.position.y), Vector3(r.end.x, y, r.end.y), Vector3(r.position.x, y, r.end.y)],
			Vector3.UP, [Vector2(0, 0), Vector2(r.size.x / 4.0, 0), Vector2(r.size.x / 4.0, r.size.y / 4.0), Vector2(0, r.size.y / 4.0)], Color.WHITE)
	var trim := tool_for(tools, &"trim")
	var cap := Color("d4d2cc")
	for ring: Vector2 in [Vector2(hx, hz), Vector2(cx, cz)]:
		TownBuilder.cbox(trim, Vector3(ring.x * 2.0, 0.7, 0.25), Vector3(0, height, ring.y), cap)
		TownBuilder.cbox(trim, Vector3(ring.x * 2.0, 0.7, 0.25), Vector3(0, height, -ring.y), cap)
		TownBuilder.cbox(trim, Vector3(0.25, 0.7, ring.y * 2.0), Vector3(ring.x, height, 0), cap)
		TownBuilder.cbox(trim, Vector3(0.25, 0.7, ring.y * 2.0), Vector3(-ring.x, height, 0), cap)


# --- office_tower

static func _tower(tools: Dictionary, spec: Dictionary, size: Vector2) -> void:
	var hx := size.x / 2.0
	var hz := size.y / 2.0
	var height := height_of(spec) - TOWER_PLANT
	var paint := tower_paint(spec.seed)
	var trim := tool_for(tools, &"trim")
	var fin := paint.darkened(0.35)
	var faces := [
		[Vector3(-hx, 0, hz), Vector3.RIGHT, Vector3.BACK, size.x], [Vector3(hx, 0, hz), Vector3.FORWARD, Vector3.RIGHT, size.y],
		[Vector3(hx, 0, -hz), Vector3.LEFT, Vector3.FORWARD, size.x], [Vector3(-hx, 0, -hz), Vector3.BACK, Vector3.LEFT, size.y],
	]
	for f in 4:
		var face: Array = faces[f]
		var length: float = face[3]
		var bays := int(maxf(roundf(length / BAY), 2.0))
		var bay := length / bays
		_render(tools, face[0], face[1], face[2], 0.0, length, bays, GROUND_FLOOR, height, paint, hash([spec.seed, f]))
		# Vertical fins between the bays draw the eye up, as on an office tower, not a housing block.
		for k in range(0, bays + 1):
			_face_box(trim, face[0], face[1], face[2], k * bay - 0.12, 0.24, GROUND_FLOOR, height - GROUND_FLOOR, 0.0, 0.35, fin)
		_shopfronts(tools, spec, face[0], face[1], face[2], length, bays, f, -1.0)
	var roof := tool_for(tools, &"roof")
	TownBuilder.quad(roof, [Vector3(-hx, height, -hz), Vector3(hx, height, -hz), Vector3(hx, height, hz), Vector3(-hx, height, hz)],
		Vector3.UP, [Vector2(0, 0), Vector2(size.x / 4.0, 0), Vector2(size.x / 4.0, size.y / 4.0), Vector2(0, size.y / 4.0)], Color.WHITE)
	var cap := fin
	TownBuilder.cbox(trim, Vector3(size.x, 1.0, 0.3), Vector3(0, height, hz - 0.15), cap)
	TownBuilder.cbox(trim, Vector3(size.x, 1.0, 0.3), Vector3(0, height, -hz + 0.15), cap)
	TownBuilder.cbox(trim, Vector3(0.3, 1.0, size.y), Vector3(hx - 0.15, height, 0), cap)
	TownBuilder.cbox(trim, Vector3(0.3, 1.0, size.y), Vector3(-hx + 0.15, height, 0), cap)
	# The lift and plant room.
	TownBuilder.cbox(trim, Vector3(size.x * 0.4, TOWER_PLANT, size.y * 0.35), Vector3(0, height, -size.y * 0.1), paint.darkened(0.15))


# --- house, semi_house

static func _house_units(spec: Dictionary) -> int:
	return 2 if spec.kind == &"semi_house" else 1


## The house's footprint in its own frame (x along the street, y as local Z).
static func _house_rect(spec: Dictionary, size: Vector2) -> Rect2:
	var units := _house_units(spec)
	var width := minf((size.x - HOUSE_SIDE_GAP * 2.0) / units, HOUSE_MAX_WIDTH) * units
	var front := size.y / 2.0 - GARDEN_FRONT
	return Rect2(-width / 2.0, front - HOUSE_DEPTH, width, HOUSE_DEPTH)


## Local x of unit `u`'s front door middle: the outer end of each half of a pair.
static func _door_x(spec: Dictionary, size: Vector2, u: int) -> float:
	var r := _house_rect(spec, size)
	if _house_units(spec) == 1:
		return r.position.x + r.size.x * 0.3
	return r.position.x + 1.4 if u == 0 else r.end.x - 1.4


static func _house(tools: Dictionary, spec: Dictionary, size: Vector2) -> void:
	var r := _house_rect(spec, size)
	var units := _house_units(spec)
	var unit := r.size.x / units
	var zf := r.end.y
	var zb := r.position.y
	var trim := tool_for(tools, &"trim")
	for u in units:
		var x0 := r.position.x + u * unit
		var paint := paint_of(spec.seed, u)
		var bays := maxf(roundf(unit / BAY), 1.0)
		_render(tools, Vector3(x0, 0, zf), Vector3.RIGHT, Vector3.BACK, 0.0, unit, bays, 0.0, HOUSE_EAVES, paint, hash([spec.seed, u, 0]))
		_render(tools, Vector3(x0 + unit, 0, zb), Vector3.LEFT, Vector3.FORWARD, 0.0, unit, bays, 0.0, HOUSE_EAVES, paint, hash([spec.seed, u, 1]))
		var door := _door_x(spec, size, u) - x0
		_face_box(trim, Vector3(x0, 0, zf), Vector3.RIGHT, Vector3.BACK, door - 0.5, 1.0, 0.0, 2.2, 0.0, 0.1, Color("4a3424"))
		# A little canopy over the door.
		_face_box(trim, Vector3(x0, 0, zf), Vector3.RIGHT, Vector3.BACK, door - 0.8, 1.6, 2.45, 0.12, 0.0, 1.0, Color("e4e0d6"))
		var mid := _door_x(spec, size, u)
		_floor(tools, Rect2(mid - 0.6, zf, 1.2, size.y / 2.0 - zf), &"concrete_floor")
	var bays := maxf(roundf(HOUSE_DEPTH / BAY), 1.0)
	_render(tools, Vector3(r.position.x, 0, zb), Vector3.BACK, Vector3.LEFT, 0.0, HOUSE_DEPTH, bays, 0.0, HOUSE_EAVES, paint_of(spec.seed, 0), hash([spec.seed, 2]))
	_render(tools, Vector3(r.end.x, 0, zf), Vector3.FORWARD, Vector3.RIGHT, 0.0, HOUSE_DEPTH, bays, 0.0, HOUSE_EAVES, paint_of(spec.seed, units - 1), hash([spec.seed, 3]))
	_house_roof(tools, spec, r)
	for run: Array in _garden_runs(spec, size):
		_garden_fence(tools, run[0], run[1], spec.seed)


## A gable roof with its ridge along the street, overhanging a little all round, and a chimney.
static func _house_roof(tools: Dictionary, spec: Dictionary, r: Rect2) -> void:
	var roof := TownBuilder.tool_for(tools, TownBuilder.material(&"roof"))
	var rise := HOUSE_DEPTH * HOUSE_PITCH
	var zc := r.get_center().y
	var eave := HOUSE_DEPTH / 2.0 + 0.4
	var ridge := HOUSE_EAVES + rise
	var x0 := r.position.x - 0.3
	var x1 := r.end.x + 0.3
	var slope := Vector2(eave, rise).length()
	var y_eave := HOUSE_EAVES - 0.4 * HOUSE_PITCH
	for side: float in [1.0, -1.0]:
		var n := Vector3(0, eave, side * rise).normalized()
		var a := Vector3(x0 if side > 0 else x1, ridge, zc)
		var b := Vector3(x1 if side > 0 else x0, ridge, zc)
		var u := (x1 - x0) / 2.4
		TownBuilder.quad(roof, [a, b, Vector3(b.x, y_eave, zc + eave * side), Vector3(a.x, y_eave, zc + eave * side)], n,
			[Vector2(0, 0), Vector2(u, 0), Vector2(u, slope / 2.4), Vector2(0, slope / 2.4)], Color.WHITE)
	var gable := tool_for(tools, &"render")
	var half := HOUSE_DEPTH / 2.0
	for end: Array in [[r.position.x, -1.0, 0], [r.end.x, 1.0, _house_units(spec) - 1]]:
		var ex: float = end[0]
		var s: float = end[1]
		TownBuilder.tri(gable, [Vector3(ex, HOUSE_EAVES, zc + half * s), Vector3(ex, ridge, zc), Vector3(ex, HOUSE_EAVES, zc - half * s)], Vector3(s, 0, 0), paint_of(spec.seed, end[2]))
	TownBuilder.cbox(TownBuilder.tool_for(tools, TownBuilder.material(&"brick")), Vector3(0.6, rise + 1.0, 0.7), Vector3(r.position.x + r.size.x * 0.25, HOUSE_EAVES + 0.2, zc - 1.0), Color.WHITE)


## The garden fence as [from, to] runs in the house's frame: round the plot with a gate gap at each
## path in the front, and for a pair a fence down the middle of the front and back gardens.
static func _garden_runs(spec: Dictionary, size: Vector2) -> Array:
	var hx := size.x / 2.0
	var hz := size.y / 2.0
	var r := _house_rect(spec, size)
	var gates: Array[float] = []
	for u in _house_units(spec):
		gates.append(_door_x(spec, size, u))
	gates.sort()
	var runs := []
	var x := -hx
	for g in gates:
		runs.append([Vector3(x, 0, hz), Vector3(g - GARDEN_GATE / 2.0, 0, hz)])
		x = g + GARDEN_GATE / 2.0
	runs.append([Vector3(x, 0, hz), Vector3(hx, 0, hz)])
	runs.append([Vector3(hx, 0, hz), Vector3(hx, 0, -hz)])
	runs.append([Vector3(hx, 0, -hz), Vector3(-hx, 0, -hz)])
	runs.append([Vector3(-hx, 0, -hz), Vector3(-hx, 0, hz)])
	if _house_units(spec) == 2:
		var mid := r.get_center().x
		runs.append([Vector3(mid, 0, hz), Vector3(mid, 0, r.end.y)])
		runs.append([Vector3(mid, 0, r.position.y), Vector3(mid, 0, -hz)])
	return runs


## A low board fence from `a` to `b`: boards between posts, white or stained by `seed`.
static func _garden_fence(tools: Dictionary, a: Vector3, b: Vector3, seed: int) -> void:
	var length := a.distance_to(b)
	if length < 0.1:
		return
	var dir := (b - a) / length
	var st := tool_for(tools, &"trim")
	var colour := Color("e8e4dc") if posmod(seed, 2) == 0 else Color("7a5a3c")
	var posts := ceili(length / 2.0)
	for k in posts + 1:
		TownBuilder.cbox(st, Vector3(0.1, GARDEN_FENCE + 0.1, 0.1), a + dir * length * k / posts, colour.darkened(0.15))
	TownBuilder.cbox(st, dir.abs() * length + (Vector3.ONE - dir.abs()) * Vector3(0.04, GARDEN_FENCE - 0.15, 0.04), (a + b) / 2.0 + Vector3.UP * 0.1, colour)


# --- motel

static func _motel(tools: Dictionary, spec: Dictionary, size: Vector2) -> void:
	var hx := size.x / 2.0
	var hz := size.y / 2.0
	var paint := paint_of(spec.seed)
	var trim := tool_for(tools, &"trim")
	var front_z := hz - MOTEL_WALKWAY
	var rooms_x1 := hx - MOTEL_STAIR
	TownBuilder.grounded_box(tool_for(tools, &"render"), Vector3(rooms_x1 + hx, FLOOR * 2.0, size.y - MOTEL_WALKWAY), Vector3((rooms_x1 - hx) / 2.0, 0, (front_z - hz) / 2.0), paint)
	var per_floor := maxi(floori((rooms_x1 + hx) / MOTEL_ROOM), 1)
	var room := (rooms_x1 + hx) / per_floor
	var door: Color = [Color("6a2a24"), Color("2a4a5a"), Color("3a5a3a")][posmod(spec.seed, 3)]
	var p0 := Vector3(-hx, 0, front_z)
	for fl in 2:
		for k in per_floor:
			var a := k * room
			var y := fl * FLOOR
			_face_box(trim, p0, Vector3.RIGHT, Vector3.BACK, a + 0.5, 0.95, y, 2.1, 0.0, 0.06, door)
			_face_box(tool_for(tools, &"glass"), p0, Vector3.RIGHT, Vector3.BACK, a + 1.8, 1.5, y + 0.9, 1.1, 0.0, 0.05, GLASS)
			_number(tools, p0, a + 0.975, y + 2.2, fl * per_floor + k + 1)
	# The upper walkway with its stair landing, the roof over it all, and the posts holding both.
	var slab := Color("b8b6b0")
	TownBuilder.cbox(trim, Vector3(size.x, 0.2, MOTEL_WALKWAY), Vector3(0, FLOOR - 0.2, hz - MOTEL_WALKWAY / 2.0), slab)
	TownBuilder.cbox(trim, Vector3(size.x + 0.4, 0.3, size.y + 0.4), Vector3(0, FLOOR * 2.0, 0), Color("6a6c6e"))
	var rail := Color("e4e2dc")
	TownBuilder.cbox(trim, Vector3(size.x, 1.0, 0.06), Vector3(0, FLOOR, hz - 0.05), rail)
	TownBuilder.cbox(trim, Vector3(0.06, 1.0, MOTEL_WALKWAY), Vector3(hx - 0.05, FLOOR, hz - MOTEL_WALKWAY / 2.0), rail)
	var posts := ceili(size.x / 4.0)
	for k in posts + 1:
		var x := -hx + 0.15 + (size.x - 0.3) * k / posts
		TownBuilder.cbox(trim, Vector3(0.18, FLOOR * 2.0, 0.18), Vector3(x, 0, hz - 0.15), rail)
	# Concrete stairs rising toward the street, beside the rooms.
	var steps := 14
	var stair_x := hx - MOTEL_STAIR / 2.0
	for s in steps:
		var top := FLOOR * (s + 1) / steps
		var z := front_z - MOTEL_STAIR_RUN + MOTEL_STAIR_RUN * (s + 0.5) / steps
		TownBuilder.cbox(trim, Vector3(MOTEL_STAIR - 0.2, top, MOTEL_STAIR_RUN / steps), Vector3(stair_x, 0, z), slab)
	_sign_on_posts(tools, Vector3(0, FLOOR * 2.0 + 0.3, hz - 0.2), minf(size.x * 0.5, 6.0), 10, true)
	_sign_on_posts(tools, Vector3(hx - 1.6, FLOOR * 2.0 + 0.3, hz - 0.2), 2.4, 11, true)


## The motel stairs' collider: one slope from the ground up to the walkway, so feet never catch a step.
static func _stair_ramp(size: Vector2) -> CollisionShape3D:
	var run := Vector2(MOTEL_STAIR_RUN, FLOOR)
	var shape := CollisionShape3D.new()
	shape.name = "Stairs"
	var box := BoxShape3D.new()
	box.size = Vector3(MOTEL_STAIR - 0.2, 0.2, run.length())
	shape.shape = box
	shape.rotation.x = -atan2(run.y, run.x)
	var front := size.y / 2.0 - MOTEL_WALKWAY
	# The slope's top face runs through the steps' noses: centre half a thickness below it.
	shape.position = Vector3(size.x / 2.0 - MOTEL_STAIR / 2.0, FLOOR / 2.0, front - MOTEL_STAIR_RUN / 2.0) \
		+ Vector3(0, -0.1, 0).rotated(Vector3.RIGHT, shape.rotation.x)
	return shape


## A door number plaque centred `at` along the motel front, bottom at `y`.
static func _number(tools: Dictionary, p0: Vector3, at: float, y: float, n: int) -> void:
	# shortcut: rooms past TexGen.DOOR_NUMBERS go unnumbered; widen the atlas if a motel needs more.
	if n > TexGen.DOOR_NUMBERS:
		return
	var cols := float(TexGen.DOOR_NUMBER_COLUMNS)
	var rows := float(TexGen.DOOR_NUMBERS / TexGen.DOOR_NUMBER_COLUMNS)
	var c := (n - 1) % TexGen.DOOR_NUMBER_COLUMNS
	var r := (n - 1) / TexGen.DOOR_NUMBER_COLUMNS
	_face_quad(tool_for(tools, &"numbers"), p0, Vector3.RIGHT, Vector3.BACK, at - 0.13, at + 0.13, y, y + 0.26, 0.04,
		[Vector2(c / cols, r / rows), Vector2((c + 1) / cols, r / rows), Vector2((c + 1) / cols, (r + 1) / rows), Vector2(c / cols, (r + 1) / rows)], Color.WHITE)


## A sign board facing +Z standing on two posts, its bottom middle at `at`.
static func _sign_on_posts(tools: Dictionary, at: Vector3, width: float, row: int, neon: bool) -> void:
	var h := width / 8.0
	var trim := tool_for(tools, &"trim")
	for side: float in [-0.35, 0.35]:
		TownBuilder.cbox(trim, Vector3(0.08, 0.5, 0.08), at + Vector3(side * width, -0.3, -0.05), FRAME)
	TownBuilder.cbox(trim, Vector3(width + 0.15, h + 0.15, 0.1), at + Vector3(0, 0.12, -0.12), Color("1a1a1c"))
	_sign(tools, at + Vector3(-width / 2.0, 0, 0), Vector3.RIGHT, Vector3.BACK, width / 2.0, 0.2, width, -0.06, row, neon)


# --- car_wash

static func _car_wash(tools: Dictionary, spec: Dictionary, size: Vector2) -> void:
	var hx := size.x / 2.0
	var hz := size.y / 2.0
	var trim := tool_for(tools, &"trim")
	var wall := Color("d8d8d4")
	var blue := Color("2a5a9a")
	var office_x1 := -hx + WASH_OFFICE
	_floor(tools, Rect2(-hx, -hz, size.x, size.y), &"concrete_floor")
	# The office: a rendered box with a window and a door on the street.
	TownBuilder.grounded_box(tool_for(tools, &"render"), Vector3(WASH_OFFICE, 3.2, size.y), Vector3(-hx + WASH_OFFICE / 2.0, 0, 0), wall)
	var p0 := Vector3(-hx, 0, hz)
	_face_box(tool_for(tools, &"glass"), p0, Vector3.RIGHT, Vector3.BACK, 0.4, 1.8, 0.9, 1.3, 0.0, 0.05, GLASS)
	_face_box(trim, p0, Vector3.RIGHT, Vector3.BACK, 2.5, 1.0, 0.0, 2.2, 0.0, 0.06, blue)
	# The bays: a back wall, low dividers, columns at the front and a canopy over all of them.
	var bays := maxi(floori((hx - office_x1) / WASH_BAY), 1)
	var bay := (hx - office_x1) / bays
	var block := tool_for(tools, &"block")
	TownBuilder.grounded_box(block, Vector3(hx - office_x1, 4.2, 0.3), Vector3((office_x1 + hx) / 2.0, 0, -hz + 0.15), wall)
	for k in bays + 1:
		var x := office_x1 + k * bay
		if k > 0:
			TownBuilder.grounded_box(block, Vector3(0.25, 3.0, size.y - 1.2), Vector3(x - 0.125 if k == bays else x, 0, -0.6), wall)
			TownBuilder.cbox(trim, Vector3(0.3, 4.2, 0.3), Vector3(x - 0.15 if k == bays else x, 0, hz - 0.3), blue)
		if k < bays:
			# A pair of brushes either side of the car's way in, near the back.
			for side: float in [0.35, bay - 0.35]:
				TownBuilder.cbox(trim, Vector3(0.45, 2.4, 0.45), Vector3(x + side, 0.15, -hz + 1.6), Color("3a7ac8") if k % 2 == 0 else Color("c83a3a"))
	TownBuilder.cbox(trim, Vector3(size.x + 0.4, 0.3, size.y + 0.4), Vector3(0, 4.2, 0), Color("e8e8e4"))
	_face_box(trim, Vector3(-hx - 0.2, 0, hz + 0.2), Vector3.RIGHT, Vector3.BACK, 0.0, size.x + 0.4, 3.7, 0.8, 0.0, 0.08, blue)
	_sign(tools, Vector3(-hx, 0, hz + 0.3), Vector3.RIGHT, Vector3.BACK, size.x / 2.0, 3.78, minf(size.x - 2.0, 5.0), 0.0, 12)


# --- workshop

static func _workshop(tools: Dictionary, spec: Dictionary, size: Vector2) -> void:
	var hx := size.x / 2.0
	var hz := size.y / 2.0
	var trim := tool_for(tools, &"trim")
	var paint := paint_of(spec.seed).darkened(0.05)
	var h: float = HEIGHTS[&"workshop"]
	var t := 0.3
	_floor(tools, Rect2(-hx, -hz, size.x, size.y), &"concrete_floor")
	for wall: AABB in _workshop_walls(size):
		TownBuilder.grounded_box(tool_for(tools, &"metal"), wall.size, Vector3(wall.get_center().x, wall.position.y, wall.get_center().z), paint)
	TownBuilder.cbox(tool_for(tools, &"roof"), Vector3(size.x + 0.3, 0.25, size.y + 0.3), Vector3(0, h, 0), Color.WHITE)
	var door := _roller_x(size)
	# The roller's housing over the opening, a side door and a window, and the sign.
	TownBuilder.cbox(trim, Vector3(ROLLER_DOOR.x + 0.3, 0.45, 0.45), Vector3(door, ROLLER_DOOR.y, hz + 0.1), Color("5a5e62"))
	var p0 := Vector3(-hx, 0, hz)
	var person := door + ROLLER_DOOR.x / 2.0 + 1.0 + hx
	_face_box(trim, p0, Vector3.RIGHT, Vector3.BACK, person, 1.0, 0.0, 2.1, 0.0, 0.06, Color("3a4048"))
	if person + 3.0 < size.x:
		_face_box(tool_for(tools, &"glass"), p0, Vector3.RIGHT, Vector3.BACK, person + 1.5, 1.4, 1.0, 1.0, 0.0, 0.05, GLASS)
	_sign(tools, p0, Vector3.RIGHT, Vector3.BACK, door + hx, ROLLER_DOOR.y + 0.5, minf(ROLLER_DOOR.x + 1.0, size.x - 1.0), 0.05, 13)
	# Inside: a bench along the back wall, tyres and a drum in the far corner, clear of the car.
	TownBuilder.cbox(trim, Vector3(minf(size.x - 2.0, 3.0), 0.9, 0.7), Vector3(hx - t - minf(size.x - 2.0, 3.0) / 2.0, 0, -hz + t + 0.35), Color("5a4a3a"))
	for k in 4:
		TownBuilder.cbox(trim, Vector3(0.65, 0.22, 0.65), Vector3(-hx + t + 0.45, k * 0.24, -hz + t + 0.45), Color("1e1e20"))
	TownBuilder.cbox(trim, Vector3(0.55, 0.85, 0.55), Vector3(-hx + t + 1.3, 0, -hz + t + 0.4), Color("a83a2a"))


## Where the roller door's middle is along the workshop front: near the left end.
static func _roller_x(size: Vector2) -> float:
	return -size.x / 2.0 + 0.8 + ROLLER_DOOR.x / 2.0


## The workshop's walls round its hollow inside, with the roller door's opening in the front.
static func _workshop_walls(size: Vector2) -> Array[AABB]:
	var hx := size.x / 2.0
	var hz := size.y / 2.0
	var h: float = HEIGHTS[&"workshop"]
	var t := 0.3
	var d0 := _roller_x(size) - ROLLER_DOOR.x / 2.0
	var d1 := d0 + ROLLER_DOOR.x
	return [
		AABB(Vector3(-hx, 0, -hz), Vector3(size.x, h, t)),
		AABB(Vector3(-hx, 0, -hz), Vector3(t, h, size.y)),
		AABB(Vector3(hx - t, 0, -hz), Vector3(t, h, size.y)),
		AABB(Vector3(-hx, 0, hz - t), Vector3(d0 + hx, h, t)),
		AABB(Vector3(d1, 0, hz - t), Vector3(hx - d1, h, t)),
		AABB(Vector3(d0, ROLLER_DOOR.y, hz - t), Vector3(ROLLER_DOOR.x, h - ROLLER_DOOR.y, t)),
	]


## The roller door, open: its own body so set_roller_door can shut it.
static func _roller_door(size: Vector2) -> StaticBody3D:
	var door := StaticBody3D.new()
	door.name = "RollerDoor"
	door.collision_layer = Layers.WORLD
	door.collision_mask = 0
	var at := Vector3(_roller_x(size), 0, size.y / 2.0 - 0.15)
	var st := MeshParts.new()
	TownBuilder.cbox(st, Vector3(ROLLER_DOOR.x, ROLLER_DOOR.y, 0.08), at, Color("9aa0a4"))
	for k in 12:
		TownBuilder.cbox(st, Vector3(ROLLER_DOOR.x, 0.03, 0.1), at + Vector3(0, ROLLER_DOOR.y * (k + 0.5) / 12.0, 0), Color("7a8084"))
	var mesh := ArrayMesh.new()
	st.commit_to(mesh, TownBuilder.material(&"trim"))
	MeshKit.add_mesh(door, "Mesh", mesh, Vector3.ZERO)
	MeshKit.add_box_shape(door, Vector3(ROLLER_DOOR.x, ROLLER_DOOR.y, 0.1), at)
	var shape: CollisionShape3D = door.get_child(door.get_child_count() - 1)
	shape.name = "Shape"
	door.get_node("Mesh").visible = false
	shape.disabled = true
	return door


# --- scrapyard

static func _scrapyard(tools: Dictionary, spec: Dictionary, size: Vector2) -> void:
	var hx := size.x / 2.0
	var hz := size.y / 2.0
	var trim := tool_for(tools, &"trim")
	var rng := RandomNumberGenerator.new()
	rng.seed = spec.seed
	_floor(tools, Rect2(-hx, -hz, size.x, size.y), &"gravel_floor")
	for run: Array in _fence_runs(size):
		_fence(tools, run[0], run[1])
	# The gates folded back inside the fence either side of the opening.
	for side: float in [-1.0, 1.0]:
		var x := side * (YARD_GATE / 2.0 + YARD_GATE / 4.0)
		_fence(tools, Vector3(x - YARD_GATE / 4.0, 0, hz - 0.5), Vector3(x + YARD_GATE / 4.0, 0, hz - 0.5))
	# Wrecks stacked along the back and the sides, flattened and stripped, in faded paint.
	var wreck := Vector3(4.0, 0.75, 1.8)
	var spots: Array[Vector3] = []
	var x := -hx + 1.0
	while x + wreck.x < hx - 1.0:
		spots.append(Vector3(x + wreck.x / 2.0, 0, -hz + 1.4))
		x += wreck.x + 0.6
	var z := -hz + 4.0
	while z + wreck.x < hz - 6.0:
		spots.append(Vector3(hx - 1.4, 1, z + wreck.x / 2.0))
		z += wreck.x + 0.6
	for at: Vector3 in spots:
		var turned := at.y > 0.5
		var stack := rng.randi_range(1, 3)
		for k in stack:
			var shift := Vector3(rng.randf_range(-0.25, 0.25), 0, rng.randf_range(-0.15, 0.15))
			var s := Vector3(wreck.z, wreck.y, wreck.x) if turned else wreck
			var colour := TexGen.PAINT_COLORS[rng.randi() % TexGen.PAINT_COLORS.size()].lerp(Color("6a4a32"), rng.randf_range(0.3, 0.6))
			TownBuilder.cbox(trim, s, Vector3(at.x, k * wreck.y, at.z) + shift, colour)
			# The flattened cabin's dark window band.
			TownBuilder.cbox(trim, s * Vector3(0.6 if not turned else 1.02, 0.25, 1.02 if not turned else 0.6), Vector3(at.x, k * wreck.y + wreck.y * 0.55, at.z) + shift, Color("1a1c1e"))
	# The office: a sheeted cabin just inside the gate, its sign over the door, and tyres by it.
	var cabin := Vector3(6.0, 2.6, 2.5)
	var cabin_at := Vector3(-hx + 1.0 + cabin.x / 2.0, 0, hz - 3.5)
	TownBuilder.cbox(tool_for(tools, &"sheet"), cabin, cabin_at, Color("8898a8"))
	_face_box(trim, Vector3(cabin_at.x - cabin.x / 2.0, 0, cabin_at.z + cabin.z / 2.0), Vector3.RIGHT, Vector3.BACK, 4.4, 0.9, 0.0, 2.0, 0.0, 0.05, Color("3a3a3a"))
	_face_box(tool_for(tools, &"glass"), Vector3(cabin_at.x - cabin.x / 2.0, 0, cabin_at.z + cabin.z / 2.0), Vector3.RIGHT, Vector3.BACK, 0.8, 2.0, 1.0, 0.9, 0.0, 0.05, GLASS)
	_sign(tools, Vector3(cabin_at.x - cabin.x / 2.0, 0, cabin_at.z + cabin.z / 2.0), Vector3.RIGHT, Vector3.BACK, cabin.x / 2.0, cabin.y + 0.05, cabin.x - 0.6, 0.0, 14)
	for k in 5:
		TownBuilder.cbox(trim, Vector3(0.7, 0.24, 0.7), Vector3(cabin_at.x + cabin.x / 2.0 + 0.8, k * 0.25, cabin_at.z - 0.2), Color("1e1e20"))


## The yard's fence as straight runs [from, to], leaving the gate in the middle of the front.
static func _fence_runs(size: Vector2) -> Array:
	var hx := size.x / 2.0 - 0.1
	var hz := size.y / 2.0 - 0.1
	var g := YARD_GATE / 2.0
	return [
		[Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz)], [Vector3(-hx, 0, -hz), Vector3(-hx, 0, hz)], [Vector3(hx, 0, -hz), Vector3(hx, 0, hz)],
		[Vector3(-hx, 0, hz), Vector3(-g, 0, hz)], [Vector3(g, 0, hz), Vector3(hx, 0, hz)],
	]


## Chain-link from `a` to `b` (axis-aligned) between pipe posts, seen from both sides.
static func _fence(tools: Dictionary, a: Vector3, b: Vector3) -> void:
	var length := a.distance_to(b)
	var dir := (b - a) / length
	var normal := dir.cross(Vector3.UP)
	var net := tool_for(tools, &"chain")
	var uv := [Vector2(0, 0), Vector2(length / 0.5, 0), Vector2(length / 0.5, FENCE_HEIGHT / 0.5), Vector2(0, FENCE_HEIGHT / 0.5)]
	TownBuilder.quad(net, [a + Vector3.UP * FENCE_HEIGHT, b + Vector3.UP * FENCE_HEIGHT, b, a], normal, uv, Color.WHITE)
	var pipe := tool_for(tools, &"trim")
	var posts := ceili(length / 2.5)
	for k in posts + 1:
		TownBuilder.cbox(pipe, Vector3(0.07, FENCE_HEIGHT + 0.1, 0.07), a + dir * length * k / posts, Color("6a6e68"))
	TownBuilder.cbox(pipe, dir.abs() * length + Vector3(0.05, 0.05, 0.05) - dir.abs() * 0.05, (a + b) / 2.0 + Vector3.UP * FENCE_HEIGHT, Color("6a6e68"))


# --- car_dealer

static func _car_dealer(tools: Dictionary, spec: Dictionary, size: Vector2) -> void:
	var hx := size.x / 2.0
	var hz := size.y / 2.0
	var trim := tool_for(tools, &"trim")
	var h: float = HEIGHTS[&"car_dealer"]
	# A pale stone floor a step up, a solid back wall, glass all round the rest under a deep roof.
	TownBuilder.cbox(trim, Vector3(size.x, 0.15, size.y), Vector3.ZERO, Color("e4e0d8"))
	TownBuilder.cbox(trim, Vector3(size.x, h, 0.3), Vector3(0, 0, -hz + 0.15), paint_of(spec.seed))
	TownBuilder.cbox(trim, Vector3(size.x + 0.6, 0.4, size.y + 0.4), Vector3(0, h, 0.2), Color("f0f0ee"))
	for pane: Array in _showroom_glass(size):
		var a: Vector3 = pane[0]
		var b: Vector3 = pane[1]
		var length := a.distance_to(b)
		var dir := (b - a) / length
		var normal := dir.cross(Vector3.UP)
		var flat := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
		var clear := tool_for(tools, &"clear_glass")
		TownBuilder.quad(clear, [a + Vector3.UP * h, b + Vector3.UP * h, b + Vector3.UP * 0.15, a + Vector3.UP * 0.15], normal, flat, CLEAR_GLASS)
		TownBuilder.quad(clear, [b + Vector3.UP * h, a + Vector3.UP * h, a + Vector3.UP * 0.15, b + Vector3.UP * 0.15], -normal, flat, CLEAR_GLASS)
		var mullions := ceili(length / 2.5)
		for k in mullions + 1:
			TownBuilder.cbox(trim, Vector3(0.08, h - 0.15, 0.08), a + dir * length * k / mullions + Vector3.UP * 0.15, FRAME)
	# The fascia and its sign, a desk and plants inside.
	_face_box(trim, Vector3(-hx - 0.3, 0, hz + 0.4), Vector3.RIGHT, Vector3.BACK, 0.0, size.x + 0.6, h - 0.5, 0.9, 0.0, 0.06, Color("1e2a3a"))
	_sign(tools, Vector3(-hx, 0, hz + 0.47), Vector3.RIGHT, Vector3.BACK, hx, h - 0.42, minf(size.x - 2.0, 6.0), 0.0, 15)
	TownBuilder.cbox(trim, Vector3(1.8, 0.75, 0.8), Vector3(hx - 2.5, 0.15, -hz + 2.0), Color("3a3a3e"))
	for x: float in [-hx + 0.7, hx - 0.7]:
		TownBuilder.cbox(trim, Vector3(0.5, 0.5, 0.5), Vector3(x, 0.15, -hz + 0.8), Color("6a5a4a"))
		TownBuilder.cbox(trim, Vector3(0.7, 0.9, 0.7), Vector3(x, 0.65, -hz + 0.8), Color("3a6a3a"))


## The showroom's glass runs [from, to]: the sides back to the wall, and the front either side of the door.
static func _showroom_glass(size: Vector2) -> Array:
	var hx := size.x / 2.0
	var hz := size.y / 2.0
	var front := hz - 1.2
	return [
		[Vector3(-hx, 0, front), Vector3(-1.0, 0, front)], [Vector3(1.0, 0, front), Vector3(hx, 0, front)],
		[Vector3(hx, 0, front), Vector3(hx, 0, -hz + 0.3)], [Vector3(-hx, 0, -hz + 0.3), Vector3(-hx, 0, front)],
	]


## A floor laid just over the ground over `r`, so grass never shows through a yard or a shed.
static func _floor(tools: Dictionary, r: Rect2, kind: StringName) -> void:
	var y := 0.03
	TownBuilder.quad(tool_for(tools, kind), [Vector3(r.position.x, y, r.position.y), Vector3(r.end.x, y, r.position.y), Vector3(r.end.x, y, r.end.y), Vector3(r.position.x, y, r.end.y)],
		Vector3.UP, [Vector2(0, 0), Vector2(r.size.x / 4.0, 0), Vector2(r.size.x / 4.0, r.size.y / 4.0), Vector2(0, r.size.y / 4.0)], Color.WHITE)


# --- Collision, in the building's frame.

static func _colliders(spec: Dictionary, size: Vector2) -> Array[AABB]:
	var hx := size.x / 2.0
	var hz := size.y / 2.0
	var out: Array[AABB] = []
	match spec.kind:
		&"modern_block":
			var h := height_of(spec)
			var g0 := gate_x(size) - GATE.x / 2.0
			var g1 := gate_x(size) + GATE.x / 2.0
			out.append_array([
				AABB(Vector3(-hx, 0, -hz), Vector3(size.x, h, WING)),
				AABB(Vector3(-hx, 0, -hz + WING), Vector3(WING, h, size.y - WING * 2.0)),
				AABB(Vector3(hx - WING, 0, -hz + WING), Vector3(WING, h, size.y - WING * 2.0)),
				AABB(Vector3(-hx, 0, hz - WING), Vector3(g0 + hx, h, WING)),
				AABB(Vector3(g1, 0, hz - WING), Vector3(hx - g1, h, WING)),
				AABB(Vector3(g0, GATE.y, hz - WING), Vector3(GATE.x, h - GATE.y, WING)),
			])
		&"house", &"semi_house":
			var r := _house_rect(spec, size)
			out.append(AABB(Vector3(r.position.x, 0, r.position.y), Vector3(r.size.x, HOUSE_EAVES, r.size.y)))
			for run: Array in _garden_runs(spec, size):
				var a: Vector3 = run[0]
				var b: Vector3 = run[1]
				out.append(AABB(a.min(b) - Vector3(0.05, 0, 0.05), (b - a).abs() + Vector3(0.1, GARDEN_FENCE, 0.1)))
		&"office_tower":
			out.append(AABB(Vector3(-hx, 0, -hz), Vector3(size.x, height_of(spec) - TOWER_PLANT, size.y)))
		&"motel":
			var front := hz - MOTEL_WALKWAY
			out.append_array([
				AABB(Vector3(-hx, 0, -hz), Vector3(size.x - MOTEL_STAIR, FLOOR * 2.0, size.y - MOTEL_WALKWAY)),
				AABB(Vector3(-hx, FLOOR - 0.2, front), Vector3(size.x, 0.2, MOTEL_WALKWAY)),
				AABB(Vector3(-hx - 0.2, FLOOR * 2.0, -hz - 0.2), Vector3(size.x + 0.4, 0.3, size.y + 0.4)),
				AABB(Vector3(-hx, FLOOR, hz - 0.1), Vector3(size.x, 1.0, 0.1)),
				AABB(Vector3(hx - 0.1, FLOOR, front), Vector3(0.1, 1.0, MOTEL_WALKWAY)),
			])
		&"car_wash":
			var office_x1 := -hx + WASH_OFFICE
			out.append_array([
				AABB(Vector3(-hx, 0, -hz), Vector3(WASH_OFFICE, 3.2, size.y)),
				AABB(Vector3(office_x1, 0, -hz), Vector3(hx - office_x1, 4.2, 0.3)),
				AABB(Vector3(-hx - 0.2, 4.2, -hz - 0.2), Vector3(size.x + 0.4, 0.3, size.y + 0.4)),
			])
			var bays := maxi(floori((hx - office_x1) / WASH_BAY), 1)
			var bay := (hx - office_x1) / bays
			for k in range(1, bays + 1):
				var x := office_x1 + k * bay - (0.25 if k == bays else 0.125)
				out.append(AABB(Vector3(x, 0, -hz + 0.3), Vector3(0.25, 3.0, size.y - 1.5)))
				out.append(AABB(Vector3(office_x1 + k * bay - (0.3 if k == bays else 0.15), 0, hz - 0.45), Vector3(0.3, 4.2, 0.3)))
		&"workshop":
			out.append_array(_workshop_walls(size))
			out.append(AABB(Vector3(-hx - 0.15, HEIGHTS[&"workshop"], -hz - 0.15), Vector3(size.x + 0.3, 0.25, size.y + 0.3)))
		&"scrapyard":
			for run: Array in _fence_runs(size):
				var a: Vector3 = run[0]
				var b: Vector3 = run[1]
				out.append(AABB(a.min(b) - Vector3(0.05, 0, 0.05), (b - a).abs() + Vector3(0.1, FENCE_HEIGHT, 0.1)))
			out.append(AABB(Vector3(-hx + 1.0, 0, hz - 3.5 - 1.25), Vector3(6.0, 2.6, 2.5)))
			out.append(AABB(Vector3(-hx + 0.6, 0, -hz + 0.4), Vector3(size.x - 1.2, 2.4, 2.0)))
			out.append(AABB(Vector3(hx - 2.4, 0, -hz + 3.9), Vector3(2.0, 2.4, maxf(size.y - 9.9, 0.1))))
		&"car_dealer":
			var h: float = HEIGHTS[&"car_dealer"]
			out.append(AABB(Vector3(-hx, 0, -hz), Vector3(size.x, 0.15, size.y)))
			out.append(AABB(Vector3(-hx, 0, -hz), Vector3(size.x, h, 0.3)))
			out.append(AABB(Vector3(-hx - 0.3, h, -hz - 0.2), Vector3(size.x + 0.6, 0.4, size.y + 0.4)))
			for pane: Array in _showroom_glass(size):
				var a: Vector3 = pane[0]
				var b: Vector3 = pane[1]
				out.append(AABB(a.min(b) - Vector3(0.05, 0, 0.05), (b - a).abs() + Vector3(0.1, h, 0.1)))
	return out


# --- Materials

## The MeshParts gathering material `kind`'s triangles in `tools`.
static func tool_for(tools: Dictionary, kind: StringName) -> MeshParts:
	return TownBuilder.tool_for(tools, material(kind))


## A shared material: facade, roof, render, block, metal, shop_window, signs, neon, numbers, clear_glass, chain, sheet, the floors,
## or one of TownBuilder's plain vertex-coloured ones (trim, glass).
static func material(kind: StringName) -> StandardMaterial3D:
	if kind in [&"trim", &"glass"]:
		return TownBuilder.material(kind)
	if kind == &"sheet":
		return IndustryBuilder.material(&"sheet")
	if not _materials.has(kind):
		var mat: StandardMaterial3D
		match kind:
			&"facade":
				mat = TexCache.material(&"modern_facade", 0)
				mat.emission_texture = TexCache.texture(&"town_facade_lit", 0)
				mat.emission = Color.WHITE
				mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
				mat.emission_on_uv2 = true
			&"roof": mat = TexCache.material(&"concrete", 5)
			# Painted render, bare block and sheet metal: tinted by the vertex colour, with relief.
			&"render", &"block", &"metal":
				var tex: StringName = {&"render": &"render_grime", &"block": &"block_wall", &"metal": &"corrugated_wall"}[kind]
				mat = TexCache.material(tex, 0)
				mat.normal_enabled = true
				mat.normal_texture = TexCache.normal(tex, 0, {&"render": 1.5, &"block": 3.0, &"metal": 4.0}[kind])
				mat.metallic = 0.4 if kind == &"metal" else 0.0
				mat.roughness = 0.6 if kind == &"metal" else 0.92
			&"concrete_floor": mat = TexCache.material(&"concrete", 4)
			&"gravel_floor": mat = TexCache.material(&"gravel", 0)
			&"signs", &"neon", &"numbers":
				mat = TexCache.material(&"door_numbers" if kind == &"numbers" else &"modern_signs", 0)
				mat.vertex_color_use_as_albedo = false
				if kind == &"neon":
					mat.emission_texture = mat.albedo_texture
					mat.emission = Color.WHITE
					mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			# A shop's glass, dark by day and glowing warm from the lit shop at night.
			&"shop_window":
				mat = StandardMaterial3D.new()
				mat.vertex_color_use_as_albedo = true
				mat.roughness = 0.1
				mat.metallic = 0.4
				mat.emission = SHOP_LIGHT
			&"clear_glass":
				mat = StandardMaterial3D.new()
				mat.vertex_color_use_as_albedo = true
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mat.roughness = 0.05
				mat.metallic = 0.3
			&"chain":
				mat = TexCache.material(&"chain_link", 0)
				mat.vertex_color_use_as_albedo = false
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				mat.alpha_scissor_threshold = 0.5
				mat.cull_mode = BaseMaterial3D.CULL_DISABLED
				mat.metallic = 0.6
			_:
				push_error("ModernBuilder.material: unknown kind '%s'" % kind)
				return null
		mat.vertex_color_is_srgb = true
		_materials[kind] = mat
	# Every call, as the night list is cleared when a new game builds its city.
	if kind == &"facade":
		NightLights.register(_materials[kind], 1.0)
	elif kind == &"neon":
		NightLights.register(_materials[kind], 2.5)
	elif kind == &"shop_window":
		NightLights.register(_materials[kind], 0.45)
	return _materials[kind]
