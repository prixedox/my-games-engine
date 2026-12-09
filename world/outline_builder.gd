class_name OutlineBuilder
extends RefCounted
## Buildings from a map: any footprint polygon pulled up to its height, its walls dressed by its look,
## under a roof (see roof_of). EstateLayout.outlines holds them:
## {points: PackedVector2Array (3 or more, either winding), height: float (to the eaves), look:
## StringName (one of LOOKS), seed: int, and optionally roof: StringName (one of ROOFS), ridge: float
## (the ridge's direction in radians on the ground, x to z: a gabled or hipped roof then fits any
## outline), rise: float (eaves to ridge, metres), colour: Color (the walls' paint), roof_colour: Color
## (clay tiles in that colour, or sheet steel when it is nearly grey), floors: int (storeys up to the
## eaves, when they are not the look's usual height), arcade: Array of int (the walls, each the edge from
## points[i] to points[i + 1], whose ground floor stands back behind arches: a walk under the house),
## shops: Array of String (words lettered on its arcade shops' fascias, one picked per shop; without
## it the fascias carry letter-like strokes),
## towers: Array of {at: Vector2, size: float (its side), top: float (over the ground, cap and all),
## cap: StringName (one of CAPS), cap_colour: Color, trim: Color (pilasters and cornice)}}. Near the player a cell's outlines
## are one textured, colliding node (build_cell); far off the whole layout's are plain boxes in one
## mesh per cell (far).

const LOOKS: Array[StringName] = [&"block", &"house", &"civic", &"works", &"shed", &"church"]
## Detail fades out and the plain far mesh in at this distance.
const FAR_BEGIN := 230.0
## Walls reach this far below the ground's height at the outline's middle, so a slope never shows a gap.
const FOOTING := 1.5
## A house this small or smaller, whose outline its middle can see whole, gets a hipped roof.
const HIP_MAX_AREA := 260.0
const HIP_RISE := 0.45
## A house on a four-cornered, near-square-cornered outline this small or smaller gets a gabled
## roof, its ridge along the longer side, at this pitch, rising no more than GABLE_MAX_RISE.
const GABLE_MAX_AREA := 450.0
const GABLE_PITCH := deg_to_rad(38.0)
const GABLE_MAX_RISE := 6.0
## How far off square a corner may be for a gable, in radians.
const GABLE_SQUARE := deg_to_rad(15.0)
## What an outline's `roof` may say. Without one, or with one its outline cannot carry (a gable on a
## five-cornered house), roof_of decides.
const ROOFS: Array[StringName] = [&"flat", &"hipped", &"gabled"]
## Today's insulated, repainted panel blocks: a tint over the panel facade per block.
const BLOCK_PAINTS: Array[Color] = [Color("f2e6c4"), Color("e9d3b8"), Color("d8e4d0"), Color("d4dde6"), Color("ece9e2"), Color("f0d8c8"), Color("e6e0b0"), Color("ffffff")]
const PAINTS: Array[Color] = [Color("e8dcc0"), Color("d9c9a3"), Color("e3cdb6"), Color("cfd6c4"), Color("e9e2d4"), Color("d8b99a"), Color("c9d2d8")]
const FAR_COLOURS := {&"block": Color("b8b2a6"), &"house": Color("d6c8ad"), &"civic": Color("c8c4bc"), &"works": Color("9fa3a4"), &"shed": Color("a58e78"), &"church": Color("e2dccf")}
## An arcade (see `arcade` above) runs this deep behind its front, ARCADE_PIER of it the arches' thickness,
## up to ARCADE_HEIGHT (or under half the walls), an arch to about every ARCADE_BAY metres of front.
const ARCADE_DEPTH := 3.4
const ARCADE_HEIGHT := 4.6
const ARCADE_BAY := 3.8
const ARCADE_PIER := 0.7
## What a tower's `cap` may be, how tall each is in tower sides, its colour (green copper, slate, tiles)
## and its turned profile: [radius, height] in sides and cap heights, from the cornice up.
const CAPS: Array[StringName] = [&"onion", &"spire", &"pyramid"]
const CAP_HEIGHTS := {&"onion": 2.2, &"spire": 2.8, &"pyramid": 0.9}
const CAP_COLOURS := {&"onion": Color("6f9e8a"), &"spire": Color("55605f"), &"pyramid": Color("8e4a36")}
const CAP_PROFILES := {
	&"onion": [[0.56, 0.0], [0.56, 0.05], [0.66, 0.13], [0.70, 0.21], [0.66, 0.29], [0.52, 0.36], [0.30, 0.42], [0.13, 0.47],
		[0.17, 0.48], [0.17, 0.62], [0.24, 0.66], [0.22, 0.72], [0.12, 0.77], [0.04, 0.82], [0.025, 1.0], [0.0, 1.0]],
	&"spire": [[0.6, 0.0], [0.0, 1.0]],
	&"pyramid": [[0.75, 0.0], [0.0, 1.0]],
}
## A pitched roof reaches EAVES metres past the walls; a cornice CORNICE_HIGH tall stands CORNICE_OUT
## proud of the wall tops of houses, civic buildings and churches; chimneys are CHIMNEY coloured.
const EAVES := 0.45
const CORNICE_HIGH := 0.5
const CORNICE_OUT := 0.3
const CHIMNEY := Color("8f8079")
## The socle at a wall's foot (high above the ground, out from the wall) and the string course over
## the ground floor (deep, out).
const SOCLE := 0.6
const SOCLE_OUT := 0.06
const COURSE_HIGH := 0.22
const COURSE_OUT := 0.1
## A church's walls get a tall window to every CHURCH_BAY metres.
const CHURCH_BAY := 6.0
## Shopfronts under an arcade: the shops' paints (deep, as old shop joinery is), the window head above
## the floor, the fascia board's height, a door's width, the panel under the window, and the hanging
## sign's size (out from the wall, high).
const SHOP_PAINTS: Array[Color] = [Color("2f4a3a"), Color("6b2a2a"), Color("243b55"), Color("3a3a3a"), Color("5a3d24"), Color("7a6a3a"), Color("d8cdb4"), Color("4a5a2a")]
const SHOP_HEAD := 2.6
const SHOP_FASCIA := 0.55
const SHOP_DOOR := 1.0
const SHOP_SILL := 0.55
const SHOP_SIGN := Vector2(0.75, 0.5)
const SHOP_LIT := 0.75
## A `roof_colour` less saturated than this is sheet steel, not clay.
const SHEET_SATURATION := 0.16
const ROOF_COLOURS := {&"house": Color("8e4a36"), &"church": Color("6f7d7a")}


## "" when `o` can be built, else what is wrong.
static func check(o: Dictionary) -> String:
	if not o.has("points") or (o.points as PackedVector2Array).size() < 3:
		return "an outline needs 3 or more points"
	if float(o.get("height", 0.0)) <= 0.0:
		return "an outline needs a height above 0"
	if not o.get("look", &"") in LOOKS:
		return "unknown look '%s', expected one of %s" % [o.get("look", &""), LOOKS]
	if Geometry2D.triangulate_polygon(o.points).is_empty():
		return "the outline crosses itself"
	if o.has("roof") and not o.roof in ROOFS:
		return "unknown roof '%s', expected one of %s" % [o.roof, ROOFS]
	for key: String in ["colour", "roof_colour"]:
		if o.has(key) and not o[key] is Color:
			return "an outline's %s must be a Color" % key
	for t: Dictionary in o.get("towers", []):
		if not t.get("cap", &"onion") in CAPS:
			return "unknown tower cap '%s', expected one of %s" % [t.cap, CAPS]
		if float(t.get("size", 0.0)) <= 0.0 or not t.get("at") is Vector2:
			return "a tower needs an at and a size above 0"
	if o.has("shops") and not (o.shops is Array and o.shops.all(func(w: Variant) -> bool: return w is String)):
		return "an outline's shops must be an Array of String"
	if o.has("arcade") and not o.arcade is Array:
		return "an outline's arcade must be an Array of wall indices"
	if o.has("floors") and int(o.floors) < 1:
		return "an outline needs 1 or more floors"
	if o.has("rise") and float(o.rise) < 0.0:
		return "an outline's rise cannot be below 0"
	return ""


## The outlines `ids` of `layout` as one node: a StaticBody3D with a mesh per material and a trimesh.
static func build_cell(layout: EstateLayout, ids: Array) -> Node3D:
	var body := StaticBody3D.new()
	body.name = "Outlines"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var tools := {}
	var faces: Array = []
	var signs: Array[Label3D] = []
	for i: int in ids:
		_detail(layout, layout.outlines[i], tools, faces, signs)
	# Visibility ranges count from the node's origin: put it among the buildings, not at the map's corner.
	var centre := _centre_of(tools)
	var mesh := ArrayMesh.new()
	for mat: Material in tools:
		_shift(tools[mat], centre)
		var shown := _linear_of(mat)
		if shown != mat:
			_to_linear(tools[mat])
		(tools[mat] as MeshParts).commit_to(mesh, shown)
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = mesh
	mi.position = centre
	mi.visibility_range_end = FAR_BEGIN + MeshKit.FADE_MARGIN
	mi.visibility_range_end_margin = MeshKit.FADE_MARGIN
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	body.add_child(mi)
	for label in signs:
		MeshKit.show_within(label, PropBuilder.SMALL_PROP_RANGE)
		body.add_child(label)
	if not faces.is_empty():
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(PackedVector3Array(faces))
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
	return body


## Every outline of `layout` as plain boxes, one mesh per WorldCells cell, shown beyond FAR_BEGIN.
static func far(layout: EstateLayout) -> Node3D:
	var root := Node3D.new()
	root.name = "FarOutlines"
	var cells := {}
	for o: Dictionary in layout.outlines:
		var key := WorldCells.cell_of(_middle(o.points))
		if not cells.has(key):
			cells[key] = MeshParts.new()
		_plain(layout, o, cells[key])
	for key: Vector2i in cells:
		var centre := _centre_of({0: cells[key]})
		_shift(cells[key], centre)
		_to_linear(cells[key])
		var mesh := ArrayMesh.new()
		(cells[key] as MeshParts).commit_to(mesh, _far_material())
		var mi := MeshInstance3D.new()
		mi.name = "Far_%d_%d" % [key.x, key.y]
		mi.mesh = mesh
		mi.position = centre
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		MeshKit.show_beyond(mi, FAR_BEGIN)
		root.add_child(mi)
	return root


## The middle of every vertex in `tools`' parts, at ground level.
static func _centre_of(tools: Dictionary) -> Vector3:
	var box := AABB()
	var first := true
	for parts: MeshParts in tools.values():
		for v in parts.vertices:
			if first:
				box = AABB(v, Vector3.ZERO)
				first = false
			else:
				box = box.expand(v)
	var c := box.get_center()
	return Vector3(c.x, 0.0, c.z)


static func _shift(parts: MeshParts, by: Vector3) -> void:
	var moved := parts.vertices
	for k in moved.size():
		moved[k] -= by
	parts.vertices = moved


static var _far_mat: StandardMaterial3D
static var _linear := {}


## `mat` reading its vertex colours as linear: a copy when it reads them as sRGB, glowing at night
## like `mat`. The sRGB variant renders outline meshes black on some GPUs (seen on an RX 6600), so
## outlines convert their colours on the CPU instead (_to_linear), which looks the same.
static func _linear_of(mat: Material) -> Material:
	var std := mat as StandardMaterial3D
	if std == null or not std.vertex_color_is_srgb:
		return mat
	if not _linear.has(std):
		var copy: StandardMaterial3D = std.duplicate()
		copy.vertex_color_is_srgb = false
		_linear[std] = copy
	var energy := NightLights.energy_of(std)
	if energy >= 0.0:
		NightLights.register(_linear[std], energy)
	return _linear[std]


static func _to_linear(parts: MeshParts) -> void:
	var colours := parts.colours
	for k in colours.size():
		colours[k] = colours[k].srgb_to_linear()
	parts.colours = colours


static func _far_material() -> StandardMaterial3D:
	if _far_mat == null:
		_far_mat = StandardMaterial3D.new()
		_far_mat.vertex_color_use_as_albedo = true
		_far_mat.roughness = 0.9
	return _far_mat


## The outline's points wound so that walls face outwards along (b - a).orthogonal() negated: the
## polygon's area is positive in (x, z).
static func ring(points: PackedVector2Array) -> PackedVector2Array:
	var area := 0.0
	for i in points.size():
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		area += a.x * b.y - b.x * a.y
	if area < 0.0:
		var r := points.duplicate()
		r.reverse()
		return r
	return points


static func _middle(points: PackedVector2Array) -> Vector2:
	var sum := Vector2.ZERO
	for p in points:
		sum += p
	return sum / points.size()


static func area(points: PackedVector2Array) -> float:
	var a := 0.0
	for i in points.size():
		var p := points[i]
		var q := points[(i + 1) % points.size()]
		a += p.x * q.y - q.x * p.y
	return absf(a) / 2.0


## Whether `p` lies inside outline `o` grown by `grow` metres.
static func covers(o: Dictionary, p: Vector2, grow: float = 0.0) -> bool:
	if Geometry2D.is_point_in_polygon(p, o.points):
		return true
	return grow > 0.0 and edge_distance(o.points, p) <= grow


## Metres from `p` to the nearest edge of `points`.
static func edge_distance(points: PackedVector2Array, p: Vector2) -> float:
	var best := INF
	for i in points.size():
		var q := Geometry2D.get_closest_point_to_segment(p, points[i], points[(i + 1) % points.size()])
		best = minf(best, q.distance_to(p))
	return best


static func bounds(points: PackedVector2Array) -> Rect2:
	var r := Rect2(points[0], Vector2.ZERO)
	for p in points:
		r = r.expand(p)
	return r


## The walls of `o` as [a, b, outward normal (Vector2)], each wall's outside on its normal's side.
static func _walls(points: PackedVector2Array) -> Array:
	var pts := ring(points)
	var out := []
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		if a.distance_to(b) < 0.05:
			continue
		# Positive area in (x, z) runs the ring so that its outside is to the left of travel.
		var n := Vector2(b.y - a.y, a.x - b.x).normalized()
		out.append([a, b, n])
	return out


static func _detail(layout: EstateLayout, o: Dictionary, tools: Dictionary, faces: Array, signs: Array[Label3D]) -> void:
	var points: PackedVector2Array = o.points
	var height: float = o.height
	var look: StringName = o.look
	var seed: int = o.get("seed", 0)
	var base := layout.height_at(_middle(points))
	var bottom := base - FOOTING
	var top := base + height
	var paint: Color = o.get("colour", PAINTS[posmod(seed, PAINTS.size())])
	var wall := _wall_material(look, seed)
	var lit := Vector2(posmod(seed, TexGen.LIT_CELLS), posmod(seed / 7, TexGen.LIT_CELLS))
	var tile := _tile(look)
	if o.has("floors"):
		# Two storeys a texture repeat: tall old storeys stretch it to the walls' height.
		tile.y = 2.0 * height / maxi(int(o.floors), 1)
	var tint := paint if look in [&"house", &"church"] or o.has("colour") else (BLOCK_PAINTS[posmod(seed / 3, BLOCK_PAINTS.size())] if look == &"block" else Color.WHITE)
	var lights := look in [&"block", &"house", &"civic", &"church"]
	var low := base + minf(ARCADE_HEIGHT, height * 0.45)
	var walls := _walls(points)
	var dressed := look in [&"house", &"civic", &"church"]
	# The walls' parts first, so a cell's first surface stays its walls.
	TownBuilder.tool_for(tools, wall)
	var trim := TownBuilder.tool_for(tools, TownBuilder.material(&"trim"))
	# The string course runs at the arcade's top, else between the ground floor and the next, on houses
	# and civic buildings of two storeys or more.
	var storey := height / maxi(int(o.floors), 1) if o.has("floors") else tile.y / 2.0
	var course := -INF
	if look in [&"house", &"civic"] and height >= 2.0 * storey - 0.5:
		course = low if o.has("arcade") else top - (maxi(roundi(height / storey), 1) - 1) * storey
	for w: Array in walls:
		var a: Vector2 = w[0]
		var b: Vector2 = w[1]
		var n: Vector2 = w[2]
		var width := a.distance_to(b)
		# Looking at the wall from outside, right is up x outward: the left end is where u starts.
		var right := Vector3.UP.cross(Vector3(n.x, 0, n.y))
		var flip := (b - a).dot(Vector2(right.x, right.z)) < 0.0
		# A stretch of wall, x0 to x1 metres from a and y0 to y1 high, its texture counted from the
		# eaves down so the top floor always gets whole windows.
		var piece := func(x0: float, x1: float, y0: float, y1: float) -> void:
			var xl := x1 if flip else x0
			var xr := x0 if flip else x1
			var pl := a.lerp(b, xl / width)
			var pr := a.lerp(b, xr / width)
			var c := [Vector3(pl.x, y1, pl.y), Vector3(pr.x, y1, pr.y), Vector3(pr.x, y0, pr.y), Vector3(pl.x, y0, pl.y)]
			var ul := (width - xl if flip else xl) / tile.x
			var ur := (width - xr if flip else xr) / tile.x
			var uv := [Vector2(ul, (top - y1) / tile.y), Vector2(ur, (top - y1) / tile.y), Vector2(ur, (top - y0) / tile.y), Vector2(ul, (top - y0) / tile.y)]
			var uv2 := []
			if lights:
				for t: Vector2 in uv:
					uv2.append((lit + t * 2.0) / TexGen.LIT_CELLS)
			TownBuilder.quad(TownBuilder.tool_for(tools, wall), c, Vector3(n.x, 0, n.y), uv, tint, uv2)
			for k: int in [0, 1, 2, 0, 2, 3]:
				faces.append(c[k])
		if look == &"church" and width >= CHURCH_BAY and height >= 6.0:
			# Tall round-headed windows along the nave, one a bay.
			var glass := TownBuilder.tool_for(tools, TownBuilder.material(&"glass"))
			var bays := floori(width / CHURCH_BAY)
			var head := base + minf(height - 1.5, 10.0)
			for k in bays:
				var at := a.lerp(b, (k + 0.5) / bays) + n * 0.03
				_arch_at(glass, at, (b - a).normalized(), n, 1.6, base + 3.0, head, TownBuilder.GLASS)
		if dressed:
			# A string course over the ground floor, and a darker socle at the foot of the solid wall.
			if course > base:
				_ledge(trim, a, b, n, course, COURSE_HIGH, COURSE_OUT, paint.lightened(0.35))
			var gaps := _passages(o, walls, w)
			var solid := Vector2.ZERO if _arcaded(o, a, b) else Vector2(gaps.x, width - gaps.y)
			if solid.y - solid.x > 0.1:
				var dir := (b - a) / width
				_ledge(trim, a + dir * solid.x, a + dir * solid.y, n, base + SOCLE, SOCLE + FOOTING, SOCLE_OUT, paint.darkened(0.3).lerp(Color("8c8781"), 0.4))
		if _arcaded(o, a, b):
			piece.call(0.0, width, low, top)
			_arcade(tools, a, b, n, bottom, low, paint, faces, seed, o.get("shops", []), signs)
			continue
		var open := _passages(o, walls, w)
		if open == Vector2.ZERO or open.x + open.y >= width:
			piece.call(0.0, width, bottom, top)
			continue
		# A side wall an arcade meets: an arch at that end carries the walk on through.
		piece.call(0.0, width, low, top)
		piece.call(open.x, width - open.y, bottom, low)
		var paintwork := TownBuilder.tool_for(tools, TownBuilder.material(&"trim"))
		if open.x > 0.0:
			_arches(paintwork, a, b, n, 0.0, open.x, bottom, low, 1, paint, faces)
		if open.y > 0.0:
			_arches(paintwork, a, b, n, width - open.y, width, bottom, low, 1, paint, faces)
	_roof(o, top, paint, tools, faces)
	if look in [&"house", &"civic", &"church"]:
		_cornice(points, top, TownBuilder.tool_for(tools, TownBuilder.material(&"trim")), paint.lightened(0.35))
	for t: Dictionary in o.get("towers", []):
		var shaft := TownBuilder.tool_for(tools, TownBuilder.material(&"trim"))
		_tower(o, t, base, bottom, paint, shaft, shaft, TownBuilder.tool_for(tools, TownBuilder.material(&"glass")), faces, true)


## Metres of wall one texture repeat covers, across and up.
static func _tile(look: StringName) -> Vector2:
	match look:
		&"block": return Vector2(2.0 * BuildingBuilder.BAY_WIDTH, 2.0 * BuildingBuilder.FLOOR_HEIGHT)
		&"house", &"church": return Vector2(2.0 * TownBuilder.BAY, 2.0 * TownBuilder.FLOOR)
		&"civic": return Vector2(2.0 * TownBuilder.BAY, 2.0 * TownBuilder.FLOOR)
	return Vector2(4.0, 4.0)


static func _wall_material(look: StringName, seed: int) -> Material:
	match look:
		&"block": return _block_material(seed)
		&"house": return TownBuilder.facade_material(posmod(seed, TexGen.TOWN_STYLES))
		&"church": return TownBuilder.material(&"trim")
		&"civic": return _civic_material()
		&"works": return IndustryBuilder.material(&"sheet" if posmod(seed, 3) != 0 else &"brick")
	return TownBuilder.material(&"brick")


static var _civic: StandardMaterial3D
static var _blocks := {}


## The panel facade, taking each block's tint from its vertex colour: a copy, so the estate blocks
## (BuildingBuilder) keep theirs untinted.
static func _block_material(seed: int) -> StandardMaterial3D:
	var key := posmod(seed, BuildingBuilder.TEXTURE_VARIANTS)
	if not _blocks.has(key):
		var m: StandardMaterial3D = BuildingBuilder.facade_material(key).duplicate()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		_blocks[key] = m
	NightLights.register(_blocks[key], 1.0)
	return _blocks[key]


static func _civic_material() -> StandardMaterial3D:
	if _civic == null:
		_civic = TexCache.material(&"modern_facade", 0)
		_civic.emission_texture = TexCache.texture(&"town_facade_lit", 0)
		_civic.emission = Color.WHITE
		_civic.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		_civic.emission_on_uv2 = true
	NightLights.register(_civic, 1.0)
	return _civic


## The roof `o` gets: its own `roof` when its outline can carry it, else a gable on a house or
## church with four near-square corners up to GABLE_MAX_AREA, a hip on one up to HIP_MAX_AREA whose
## middle sees every wall, and a flat roof on the rest.
static func roof_of(o: Dictionary) -> StringName:
	var pts := ring(o.points)
	var want: StringName = o.get("roof", &"")
	if want == &"flat":
		return &"flat"
	if o.has("ridge") and want in [&"gabled", &"hipped"]:
		return want
	if want == &"gabled" and _gable_corners(pts).size() == 4:
		return &"gabled"
	if want == &"hipped" and _can_hip(pts):
		return &"hipped"
	if not o.look in [&"house", &"church"]:
		return &"flat"
	if area(pts) <= GABLE_MAX_AREA and _gable_corners(pts).size() == 4:
		return &"gabled"
	if area(pts) <= HIP_MAX_AREA and _can_hip(pts):
		return &"hipped"
	return &"flat"


## Whether the ring's middle sees every wall, so faces from each wall up to it all lean outwards.
static func _can_hip(pts: PackedVector2Array) -> bool:
	var mid := _middle(pts)
	if not Geometry2D.is_point_in_polygon(mid, pts):
		return false
	for i in pts.size():
		# Each roof face must lean outwards from the middle: a ring wound positive keeps it so.
		if (pts[i] - mid).cross(pts[(i + 1) % pts.size()] - mid) <= 0.0:
			return false
	return true


## A positive ring of four near-square corners turned so its first side is a long one (an eave),
## or empty when the ring is not such a rectangle.
static func _gable_corners(pts: PackedVector2Array) -> PackedVector2Array:
	if pts.size() != 4:
		return PackedVector2Array()
	for i in 4:
		var into := pts[i] - pts[(i + 3) % 4]
		var out := pts[(i + 1) % 4] - pts[i]
		if absf(absf(into.angle_to(out)) - PI / 2.0) > GABLE_SQUARE:
			return PackedVector2Array()
	if pts[0].distance_to(pts[1]) >= pts[1].distance_to(pts[2]):
		return pts
	return PackedVector2Array([pts[1], pts[2], pts[3], pts[0]])


static func _roof(o: Dictionary, top: float, paint: Color, tools: Dictionary, faces: Array) -> void:
	var pts := ring(o.points)
	var look: StringName = o.look
	var roof_colour: Color = ROOF_COLOURS.get(look, Color("8a8580"))
	var tint := roof_colour if look == &"church" else Color.WHITE
	var pitch := _planes(o, pts)
	if not pitch.is_empty():
		var roofing := _roofing(o)
		var trims := TownBuilder.tool_for(tools, TownBuilder.material(&"trim"))
		_pitched(pts, pitch, top, TownBuilder.tool_for(tools, roofing[0]), roofing[1], trims, paint, faces, EAVES)
		if look in [&"house", &"civic"] and area(pts) >= 40.0:
			_chimneys(o, pts, pitch, top, trims)
		return
	if o.has("roof_colour") and roof_of(o) == &"flat":
		var flat := TownBuilder.tool_for(tools, TownBuilder.material(&"plaster"))
		var cut := Geometry2D.triangulate_polygon(pts)
		for k in range(0, cut.size(), 3):
			_face(flat, [Vector3(pts[cut[k]].x, top, pts[cut[k]].y), Vector3(pts[cut[k + 1]].x, top, pts[cut[k + 1]].y), Vector3(pts[cut[k + 2]].x, top, pts[cut[k + 2]].y)], Vector3.UP, o.roof_colour, faces, 0.25)
		return
	match roof_of(o):
		&"gabled":
			var q := _gable_corners(pts)
			var depth := q[1].distance_to(q[2])
			var rise := minf(depth / 2.0 * tan(GABLE_PITCH), GABLE_MAX_RISE)
			var ridge_a := (q[3] + q[0]) / 2.0
			var ridge_b := (q[1] + q[2]) / 2.0
			var c := func(p: Vector2, h: float) -> Vector3: return Vector3(p.x, h, p.y)
			var tiles := TownBuilder.tool_for(tools, TownBuilder.material(&"roof"))
			var ra: Vector3 = c.call(ridge_a, top + rise)
			var rb: Vector3 = c.call(ridge_b, top + rise)
			# The two slopes, each as two triangles, facing up and out over its eave.
			_face(tiles, [c.call(q[0], top), c.call(q[1], top), rb], Vector3.UP, tint, faces)
			_face(tiles, [c.call(q[0], top), rb, ra], Vector3.UP, tint, faces)
			_face(tiles, [c.call(q[2], top), c.call(q[3], top), ra], Vector3.UP, tint, faces)
			_face(tiles, [c.call(q[2], top), ra, rb], Vector3.UP, tint, faces)
			# The gable ends: wall up to the ridge, in the house's paint.
			var wall := TownBuilder.tool_for(tools, TownBuilder.material(&"plaster"))
			for end: Array in [[q[1], q[2], rb, ridge_b - _middle(q)], [q[3], q[0], ra, ridge_a - _middle(q)]]:
				var out := Vector3(end[3].x, 0, end[3].y).normalized()
				_face(wall, [c.call(end[0], top), c.call(end[1], top), end[2]], out, paint, faces)
		&"hipped":
			var mid := _middle(pts)
			var apex := Vector3(mid.x, top + sqrt(area(pts)) * HIP_RISE, mid.y)
			var tiles := TownBuilder.tool_for(tools, TownBuilder.material(&"roof"))
			for i in pts.size():
				var a := pts[i]
				var b := pts[(i + 1) % pts.size()]
				_face(tiles, [Vector3(a.x, top, a.y), apex, Vector3(b.x, top, b.y)], Vector3.UP, tint, faces)
		_:
			var tool := TownBuilder.tool_for(tools, TownBuilder.material(&"plaster") if look != &"house" else TownBuilder.material(&"roof"))
			var tris := Geometry2D.triangulate_polygon(pts)
			for k in range(0, tris.size(), 3):
				var a := pts[tris[k]]
				var b := pts[tris[k + 1]]
				var d := pts[tris[k + 2]]
				_face(tool, [Vector3(a.x, top, a.y), Vector3(b.x, top, b.y), Vector3(d.x, top, d.y)], Vector3.UP, Color.WHITE, faces, 0.25)


## The roof planes of an outline with a `ridge`: [ground normal n, offset k] pairs, each rising
## `slope` metres per metre from where n·x = k (an eave) inwards; a hipped roof adds one plane from
## each end. Empty when `o` has no ridge or roof_of says flat.
static func _planes(o: Dictionary, pts: PackedVector2Array) -> Dictionary:
	var kind := roof_of(o)
	if not o.has("ridge") or kind == &"flat":
		return {}
	var along := Vector2.from_angle(float(o.ridge))
	var across := along.orthogonal()
	var u := Vector2(INF, -INF)
	var v := Vector2(INF, -INF)
	for p in pts:
		u = Vector2(minf(u.x, p.dot(along)), maxf(u.y, p.dot(along)))
		v = Vector2(minf(v.x, p.dot(across)), maxf(v.y, p.dot(across)))
	var half := (v.y - v.x) / 2.0
	if half < 0.5:
		return {}
	var rise: float = o.get("rise", minf(half * tan(GABLE_PITCH), GABLE_MAX_RISE))
	var planes := [[across, v.y], [-across, -v.x]]
	if kind == &"hipped":
		planes += [[along, u.y], [-along, -u.x]]
	return {planes = planes, slope = maxf(rise, 0.0) / half}


## Height above the eaves at `p` under `pitch` (from _planes): the lowest plane there.
static func _rise_at(pitch: Dictionary, p: Vector2) -> float:
	var lowest := INF
	for plane: Array in pitch.planes:
		lowest = minf(lowest, pitch.slope * (plane[1] - (plane[0] as Vector2).dot(p)))
	return maxf(lowest, 0.0)


## `poly` (convex) cut down to where n·x <= k.
static func _clip(poly: PackedVector2Array, n: Vector2, k: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var da := n.dot(a) - k
		var db := n.dot(b) - k
		if da <= 0.0:
			out.append(a)
		if (da < 0.0) != (db < 0.0) and absf(da - db) > 1e-9:
			out.append(a.lerp(b, da / (da - db)))
	return out


## A pitched roof over `pts` under `pitch`: each plane over the part of the outline where it is the
## lowest, and the walls carried up under it (gables, and the sides of any wing the ridge crosses).
static func _pitched(pts: PackedVector2Array, pitch: Dictionary, top: float, roof: MeshParts, roof_tint: Color, wall: MeshParts, wall_tint: Color, faces: Array, eaves := 0.0) -> void:
	# The roof reaches `eaves` past the walls, falling on down its slopes, a soffit in shade under it.
	var cover := pts
	if eaves > 0.0:
		var grown := Geometry2D.offset_polygon(pts, eaves, Geometry2D.JOIN_MITER)
		if grown.size() == 1:
			cover = grown[0]
	var box := bounds(cover).grow(1.0)
	var whole := PackedVector2Array([box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)])
	var planes: Array = pitch.planes
	var slope: float = pitch.slope
	for i in planes.size():
		var n: Vector2 = planes[i][0]
		var k: float = planes[i][1]
		var region := whole
		for j in planes.size():
			if j != i:
				# Plane i is the lower where slope * (k_i - n_i·x) <= slope * (k_j - n_j·x).
				region = _clip(region, (planes[j][0] as Vector2) - n, float(planes[j][1]) - k)
		if region.size() < 3:
			continue
		var normal := Vector3(slope * n.x, 1.0, slope * n.y).normalized()
		var stretch := sqrt(1.0 + slope * slope)
		for piece: PackedVector2Array in Geometry2D.intersect_polygons(cover, region):
			var tris := Geometry2D.triangulate_polygon(piece)
			for t in range(0, tris.size(), 3):
				var tri: Array[Vector3] = []
				for c in 3:
					var p := piece[tris[t + c]]
					tri.append(Vector3(p.x, top + maxf(slope * (k - n.dot(p)), -slope * eaves), p.y))
				_slope(roof, tri, normal, n, stretch, roof_tint, faces)
				if eaves > 0.0:
					_face(wall, [tri[0], tri[1], tri[2]], -normal, wall_tint.darkened(0.45), [])
	# Wall tops follow the roof: split each wall where the lowest plane changes and fill up to it.
	for w: Array in _walls(pts):
		var a: Vector2 = w[0]
		var b: Vector2 = w[1]
		var out := Vector3(w[2].x, 0, w[2].y)
		var cuts := [0.0, 1.0]
		for i in planes.size():
			for j in range(i + 1, planes.size()):
				var dn: Vector2 = (planes[i][0] as Vector2) - planes[j][0]
				var dk: float = float(planes[i][1]) - planes[j][1]
				var den := dn.dot(b - a)
				if absf(den) > 1e-9:
					var t := (dk - dn.dot(a)) / den
					if t > 0.0 and t < 1.0:
						cuts.append(t)
		cuts.sort()
		for c in cuts.size() - 1:
			var p := a.lerp(b, cuts[c])
			var q := a.lerp(b, cuts[c + 1])
			var hp := top + _rise_at(pitch, p)
			var hq := top + _rise_at(pitch, q)
			var lp := Vector3(p.x, top, p.y)
			var lq := Vector3(q.x, top, q.y)
			for tri: Array in [[lp, lq, Vector3(q.x, hq, q.y)], [lp, Vector3(q.x, hq, q.y), Vector3(p.x, hp, p.y)]]:
				if (tri[1] - tri[0]).cross(tri[2] - tri[0]).length() > 1e-4:
					_face(wall, tri, out, wall_tint, faces)


## The ground under `o`'s arcades, a strip behind each arcaded wall: pave it (EstateLayout.area), or
## the land under the house (grass) shows on the walk.
static func arcade_walks(o: Dictionary) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for w: Array in _walls(o.points):
		if _arcaded(o, w[0], w[1]):
			var a: Vector2 = w[0]
			var b: Vector2 = w[1]
			var n: Vector2 = w[2]
			out.append(PackedVector2Array([a + n * 0.2, b + n * 0.2, b - n * ARCADE_DEPTH, a - n * ARCADE_DEPTH]))
	return out

## Whether the wall a-b of `o` is one its `arcade` lists (by either winding of the points).
static func _arcaded(o: Dictionary, a: Vector2, b: Vector2) -> bool:
	if not o.has("arcade"):
		return false
	var points: PackedVector2Array = o.points
	for i: int in o.arcade:
		var p := points[posmod(i, points.size())]
		var q := points[posmod(i + 1, points.size())]
		if (p.is_equal_approx(a) and q.is_equal_approx(b)) or (p.is_equal_approx(b) and q.is_equal_approx(a)):
			return true
	return false


## How far from each end, [from a, from b], the ground floor of wall a-b opens into an arcade it meets
## at that corner, so the walk under a row's arcades runs on through its party walls.
static func _passages(o: Dictionary, walls: Array, w: Array) -> Vector2:
	var open := Vector2.ZERO
	if not o.has("arcade") or _arcaded(o, w[0], w[1]):
		return open
	for other: Array in walls:
		if _arcaded(o, other[0], other[1]):
			for corner: Vector2 in [other[0], other[1]]:
				if corner.is_equal_approx(w[0]):
					open.x = ARCADE_DEPTH
				if corner.is_equal_approx(w[1]):
					open.y = ARCADE_DEPTH
	return open


## An arcade's front from `from` to `to` (metres along the wall a-b, outward `n`): piers carrying
## round-headed arches, ARCADE_PIER thick, its face and its inside both shown, from `bottom` up to
## `low`, the floor above's sill; `bays` arches.
static func _arches(tool: MeshParts, a: Vector2, b: Vector2, n: Vector2, from: float, to: float, bottom: float, low: float, bays: int, paint: Color, faces: Array) -> void:
	var dir := (b - a).normalized()
	var out := Vector3(n.x, 0, n.y)
	var at := func(x: float, y: float, d: float) -> Vector3:
		var g := a + dir * x - n * d
		return Vector3(g.x, y, g.y)
	var bay := (to - from) / bays
	var width := bay - ARCADE_PIER
	var spring := maxf(low - 0.35 - width / 2.0, bottom + FOOTING + 2.2)
	var radius := minf(width / 2.0, low - 0.35 - spring)
	const SIDES := 8
	for k in bays:
		var x0 := from + k * bay
		var mid := x0 + bay / 2.0
		var o0 := mid - width / 2.0
		var o1 := mid + width / 2.0
		var arc: Array[Vector2] = []
		for s in SIDES + 1:
			var t := PI * s / SIDES
			arc.append(Vector2(mid + cos(t) * width / 2.0, spring + sin(t) * radius))
		for side: Array in [[0.0, out], [ARCADE_PIER, -out]]:
			var d: float = side[0]
			var face: Vector3 = side[1]
			# Half a pier each side of the opening, the full height.
			for x: Vector2 in [Vector2(x0, o0), Vector2(o1, x0 + bay)]:
				_face(tool, [at.call(x.x, low, d), at.call(x.y, low, d), at.call(x.y, bottom, d)], face, paint, faces)
				_face(tool, [at.call(x.x, low, d), at.call(x.y, bottom, d), at.call(x.x, bottom, d)], face, paint, faces)
			# The spandrel: the arch's curve up to the sill, fanned from the nearer top corner.
			for s in SIDES:
				var p := arc[s]
				var q := arc[s + 1]
				var corner := o1 if s < SIDES / 2 else o0
				_face(tool, [at.call(p.x, p.y, d), at.call(q.x, q.y, d), at.call(corner, low, d)], face, paint, faces)
			_face(tool, [at.call(o0, low, d), at.call(o1, low, d), at.call(mid, spring + radius, d)], face, paint, faces)
		# The arch's underside and the piers' sides, through the arcade's thickness.
		for s in SIDES:
			var p := arc[s]
			var q := arc[s + 1]
			var down := Vector3(0, -1, 0)
			_face(tool, [at.call(p.x, p.y, 0.0), at.call(q.x, q.y, 0.0), at.call(q.x, q.y, ARCADE_PIER)], down, paint.darkened(0.1), faces)
			_face(tool, [at.call(p.x, p.y, 0.0), at.call(q.x, q.y, ARCADE_PIER), at.call(p.x, p.y, ARCADE_PIER)], down, paint.darkened(0.1), faces)
		for edge: Array in [[o0, Vector3(dir.x, 0, dir.y)], [o1, -Vector3(dir.x, 0, dir.y)]]:
			var x: float = edge[0]
			_face(tool, [at.call(x, spring, 0.0), at.call(x, spring, ARCADE_PIER), at.call(x, bottom, ARCADE_PIER)], edge[1], paint.darkened(0.1), faces)
			_face(tool, [at.call(x, spring, 0.0), at.call(x, bottom, ARCADE_PIER), at.call(x, bottom, 0.0)], edge[1], paint.darkened(0.1), faces)


## The arcade under wall a-b: its arched front, the ceiling, and the shopfronts at the back.
static func _arcade(tools: Dictionary, a: Vector2, b: Vector2, n: Vector2, bottom: float, low: float, paint: Color, faces: Array, seed: int, words: Array, signs: Array[Label3D]) -> void:
	var length := a.distance_to(b)
	var bays := maxi(1, roundi(length / ARCADE_BAY))
	var paintwork := TownBuilder.tool_for(tools, TownBuilder.material(&"trim"))
	_arches(paintwork, a, b, n, 0.0, length, bottom, low, bays, paint, faces)
	var dir := (b - a).normalized()
	var at := func(x: float, y: float, d: float) -> Vector3:
		var g := a + dir * x - n * d
		return Vector3(g.x, y, g.y)
	var lime := paint.lightened(0.5)
	_face(paintwork, [at.call(0.0, low, ARCADE_PIER), at.call(length, low, ARCADE_PIER), at.call(length, low, ARCADE_DEPTH)], Vector3.DOWN, lime, faces)
	_face(paintwork, [at.call(0.0, low, ARCADE_PIER), at.call(length, low, ARCADE_DEPTH), at.call(0.0, low, ARCADE_DEPTH)], Vector3.DOWN, lime, faces)
	var out := Vector3(n.x, 0, n.y)
	_face(paintwork, [at.call(0.0, low, ARCADE_DEPTH), at.call(length, low, ARCADE_DEPTH), at.call(length, bottom, ARCADE_DEPTH)], out, lime, faces)
	_face(paintwork, [at.call(0.0, low, ARCADE_DEPTH), at.call(length, bottom, ARCADE_DEPTH), at.call(0.0, bottom, ARCADE_DEPTH)], out, lime, faces)
	var bay := length / bays
	for k in bays:
		_shopfront(paintwork, TownBuilder.tool_for(tools, TownBuilder.material(&"glass")), TownBuilder.tool_for(tools, TownBuilder.material(&"shop_glass")), at, out, Vector3(dir.x, 0, dir.y), k * bay, (k + 1) * bay, bottom + FOOTING, low, seed * 31 + k, words, signs)


## One bay's shop at the back of an arcade, `x0` to `x1` along it (`at` maps metres along, height and
## depth in to a point): a painted surround, a fascia board lettered in a light colour, a door at one
## end, a display window with a mullion over a low panel, and a sign hung from the ceiling on a
## bracket. SHOP_LIT of the shops glow after dark (`lit`), the rest stay `dark`. Show only: none of
## it goes into `faces`. With `words`, the fascia is lettered with one of them (a Label3D into `signs`).
static func _shopfront(paint: MeshParts, dark: MeshParts, lit: MeshParts, at: Callable, out: Vector3, along: Vector3, x0: float, x1: float, floor: float, low: float, seed: int, words: Array, signs: Array[Label3D]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var frame: Color = SHOP_PAINTS[rng.randi() % SHOP_PAINTS.size()]
	var wood := Color("4a3426").lerp(frame, 0.25)
	var back := ARCADE_DEPTH - 0.02
	var panel := func(tool: MeshParts, l: float, r: float, y0: float, y1: float, d: float, colour: Color) -> void:
		_face(tool, [at.call(l, y1, d), at.call(r, y1, d), at.call(r, y0, d)], out, colour, [])
		_face(tool, [at.call(l, y1, d), at.call(r, y0, d), at.call(l, y0, d)], out, colour, [])
	var l := x0 + ARCADE_PIER / 2.0 + 0.15
	var r := x1 - ARCADE_PIER / 2.0 - 0.15
	var head := minf(floor + SHOP_HEAD, low - 0.3)
	panel.call(paint, l, r, floor, head + SHOP_FASCIA, back, frame)
	# The fascia board stands out a hand's breadth, its letters a little further.
	panel.call(paint, l, r, head, head + SHOP_FASCIA, back - 0.08, frame.darkened(0.15))
	var letters := rng.randi_range(5, 10)
	var pitch := minf((r - l - 0.6) / letters, 0.26)
	var start := (l + r) / 2.0 - pitch * letters / 2.0
	var ink := (Color("d9b65a") if rng.randf() < 0.5 else Color("efe4c4")) if frame.get_luminance() < 0.5 else Color("2a2522")
	var cap := head + SHOP_FASCIA - 0.15
	if not words.is_empty():
		var label := PropBuilder.letters(words[posmod(seed, words.size())], SHOP_FASCIA, ink, r - l - 0.3)
		label.position = at.call((l + r) / 2.0, head + SHOP_FASCIA / 2.0, back - 0.09)
		label.rotation.y = atan2(out.x, out.z)
		signs.append(label)
		letters = 0
	for i in letters:
		# A gap between words now and then; otherwise strokes of a letter's width, capitals a little taller.
		if i > 0 and i < letters - 1 and rng.randf() < 0.15:
			continue
		var wide := pitch * rng.randf_range(0.35, 0.7)
		var x := start + i * pitch + (pitch - wide) / 2.0
		panel.call(paint, x, x + wide, head + 0.15, cap + (0.04 if i == 0 else 0.0), back - 0.1, ink)
	# Most shops keep their lights on after dark.
	var glass := lit if rng.randf() < SHOP_LIT else dark
	var door_left := rng.randf() < 0.5
	var door := Vector2(l + 0.12, l + 0.12 + SHOP_DOOR) if door_left else Vector2(r - 0.12 - SHOP_DOOR, r - 0.12)
	panel.call(paint, door.x, door.y, floor, head - 0.12, back - 0.04, wood)
	panel.call(glass, door.x + 0.18, door.y - 0.18, floor + 1.1, head - 0.3, back - 0.06, TownBuilder.GLASS)
	var wl := (door.y if door_left else l) + 0.15
	var wr := (r if door_left else door.x) - 0.15
	if wr - wl > 0.6:
		panel.call(paint, wl, wr, floor, floor + SHOP_SILL, back - 0.04, frame.darkened(0.25))
		panel.call(glass, wl, wr, floor + SHOP_SILL, head - 0.12, back - 0.04, TownBuilder.GLASS)
		var mid := (wl + wr) / 2.0
		panel.call(paint, mid - 0.05, mid + 0.05, floor + SHOP_SILL, head - 0.12, back - 0.06, frame)
	# The hanging sign, square to the wall, both faces showing, on a bar from the ceiling.
	var x := (l + r) / 2.0
	var y1 := low - 0.25
	var y0 := y1 - SHOP_SIGN.y
	var d0 := back - 0.4
	var d1 := d0 - SHOP_SIGN.x
	var sign: Color = SHOP_PAINTS[rng.randi() % SHOP_PAINTS.size()]
	for side: Vector3 in [along, -along]:
		var off := 0.02 if side == along else -0.02
		_face(paint, [at.call(x + off, y1, d0), at.call(x + off, y1, d1), at.call(x + off, y0, d1)], side, sign, [])
		_face(paint, [at.call(x + off, y1, d0), at.call(x + off, y0, d1), at.call(x + off, y0, d0)], side, sign, [])
		_face(paint, [at.call(x + off * 1.5, y1 - 0.12, d0 - 0.12), at.call(x + off * 1.5, y1 - 0.12, d1 + 0.12), at.call(x + off * 1.5, y0 + 0.12, d1 + 0.12)], side, ink if sign.get_luminance() < 0.5 else Color("2a2522"), [])
		_face(paint, [at.call(x + off * 1.5, y1 - 0.12, d0 - 0.12), at.call(x + off * 1.5, y0 + 0.12, d1 + 0.12), at.call(x + off * 1.5, y0 + 0.12, d0 - 0.12)], side, ink if sign.get_luminance() < 0.5 else Color("2a2522"), [])
		_face(paint, [at.call(x + off, low, (d0 + d1) / 2.0 - 0.03), at.call(x + off, low, (d0 + d1) / 2.0 + 0.03), at.call(x + off, y1, (d0 + d1) / 2.0 + 0.03)], side, Color("2b2b2b"), [])
		_face(paint, [at.call(x + off, low, (d0 + d1) / 2.0 - 0.03), at.call(x + off, y1, (d0 + d1) / 2.0 + 0.03), at.call(x + off, y1, (d0 + d1) / 2.0 - 0.03)], side, Color("2b2b2b"), [])


## A church tower of `o` (one of its `towers`): a square shaft turned to the outline's ridge, pilasters
## up its corners, a belfry arch and a clock each side, under its cap. `detail` false leaves out the
## openings and clocks (the far mesh); `shaft`, `cap` and `glass` may all be the same parts.
static func _tower(o: Dictionary, t: Dictionary, base: float, bottom: float, paint: Color, shaft: MeshParts, roofing: MeshParts, glass: MeshParts, faces: Array, detail: bool) -> void:
	var size: float = t.size
	var kind: StringName = t.get("cap", &"onion")
	var cap_height: float = CAP_HEIGHTS[kind] * size
	# The shaft stands clear of the roof's ridge, whatever the scan says.
	var top := base + maxf(float(t.top) - cap_height, float(o.height) + float(o.get("rise", 0.0)) + 2.0)
	var at: Vector2 = t.at
	var along := Vector2.from_angle(float(o.get("ridge", 0.0)))
	var across := along.orthogonal()
	var trim: Color = t.get("trim", paint.darkened(0.2))
	var half := size / 2.0
	_prism(shaft, at, along * half, across * half, bottom, top, paint, faces)
	# Corner pilasters, and a cornice under the cap.
	for corner: Vector2 in [along + across, along - across, -along + across, -along - across]:
		_prism(shaft, at + corner * (half - 0.3), along * 0.4, across * 0.4, bottom, top, trim, faces)
	_prism(shaft, at, along * (half + 0.35), across * (half + 0.35), top - 0.6, top, trim, faces)
	if detail:
		for side: Vector2 in [along, -along, across, -across]:
			var face := at + side * (half + 0.03)
			var flat := side.orthogonal()
			var opening := size * 0.32
			var sill := top - 1.2 - size * 0.55
			# The belfry's round-headed opening, then the clock face below it.
			_arch_at(glass, face, flat, side, opening, sill, sill + size * 0.55, TownBuilder.GLASS)
			var clock := Vector3(face.x, sill - size * 0.3, face.y) + Vector3(side.x, 0, side.y) * 0.02
			_disc_at(shaft, clock, Vector3(flat.x, 0, flat.y), Vector3(side.x, 0, side.y), size * 0.2, Color("f2eee2"))
			_disc_at(glass, clock + Vector3(side.x, 0, side.y) * 0.02, Vector3(flat.x, 0, flat.y), Vector3(side.x, 0, side.y), size * 0.03, Color("202020"))
	var profile: Array = CAP_PROFILES[kind]
	var sides := 4 if kind == &"pyramid" else (8 if kind == &"spire" or not detail else 16)
	var turn := along.angle() + (PI / 4.0 if kind == &"pyramid" else 0.0)
	_lathe(roofing, at, top, profile, size, cap_height, sides, turn, t.get("cap_colour", CAP_COLOURS[kind]))


## A box over the ground from `at`, its half sides `a` and `b` (perpendicular), from y0 up to y1, all
## four walls and its top; the walls into `faces`.
static func _prism(tool: MeshParts, at: Vector2, a: Vector2, b: Vector2, y0: float, y1: float, colour: Color, faces: Array) -> void:
	var c := [at + a + b, at + a - b, at - a - b, at - a + b]
	for i in 4:
		var p: Vector2 = c[i]
		var q: Vector2 = c[(i + 1) % 4]
		var out := Vector3(((p + q) / 2.0 - at).x, 0, ((p + q) / 2.0 - at).y)
		_face(tool, [Vector3(p.x, y1, p.y), Vector3(q.x, y1, q.y), Vector3(q.x, y0, q.y)], out, colour, faces)
		_face(tool, [Vector3(p.x, y1, p.y), Vector3(q.x, y0, q.y), Vector3(p.x, y0, p.y)], out, colour, faces)
	_face(tool, [Vector3(c[0].x, y1, c[0].y), Vector3(c[1].x, y1, c[1].y), Vector3(c[2].x, y1, c[2].y)], Vector3.UP, colour, [])
	_face(tool, [Vector3(c[0].x, y1, c[0].y), Vector3(c[2].x, y1, c[2].y), Vector3(c[3].x, y1, c[3].y)], Vector3.UP, colour, [])


## A round-headed opening on a wall at `face` (ground point), `width` wide along `flat`, facing `out`,
## from `sill` to `head`.
static func _arch_at(tool: MeshParts, face: Vector2, flat: Vector2, out: Vector2, width: float, sill: float, head: float, colour: Color) -> void:
	var r := width / 2.0
	var spring := head - r
	var o := Vector3(out.x, 0, out.y)
	var p := func(x: float, y: float) -> Vector3: return Vector3(face.x + flat.x * x, y, face.y + flat.y * x)
	_face(tool, [p.call(-r, spring), p.call(r, spring), p.call(r, sill)], o, colour, [])
	_face(tool, [p.call(-r, spring), p.call(r, sill), p.call(-r, sill)], o, colour, [])
	for s in 8:
		var a := PI * s / 8.0
		var b := PI * (s + 1) / 8.0
		_face(tool, [p.call(0.0, spring), p.call(cos(a) * r, spring + sin(a) * r), p.call(cos(b) * r, spring + sin(b) * r)], o, colour, [])


## A disc of `radius` at `centre` in the plane of `right` and up, facing `out`.
static func _disc_at(tool: MeshParts, centre: Vector3, right: Vector3, out: Vector3, radius: float, colour: Color) -> void:
	for s in 16:
		var a := TAU * s / 16.0
		var b := TAU * (s + 1) / 16.0
		_face(tool, [centre, centre + (right * cos(a) + Vector3.UP * sin(a)) * radius, centre + (right * cos(b) + Vector3.UP * sin(b)) * radius], out, colour, [])


## A surface turned about the upright through `at` from y = `y0`: `profile` holds [radius in `size`s,
## height in `height`s] from the bottom up; `sides` facets, the first at `turn` radians. Smooth shaded.
static func _lathe(tool: MeshParts, at: Vector2, y0: float, profile: Array, size: float, height: float, sides: int, turn: float, colour: Color) -> void:
	var ring := func(k: int, s: int) -> Vector3:
		var a := turn + TAU * s / sides
		var r: float = profile[k][0] * size
		return Vector3(at.x + cos(a) * r, y0 + float(profile[k][1]) * height, at.y + sin(a) * r)
	var normal := func(k: int, s: int) -> Vector3:
		# Across the profile's run at this point, turned outwards.
		var lo: Array = profile[maxi(k - 1, 0)]
		var hi: Array = profile[mini(k + 1, profile.size() - 1)]
		var dr := (float(hi[0]) - float(lo[0])) * size
		var dy := (float(hi[1]) - float(lo[1])) * height
		var a := turn + TAU * s / sides
		var smooth := sides > 6
		if not smooth:
			a = turn + TAU * (s + 0.5) / sides
		return Vector3(cos(a) * dy, -dr, sin(a) * dy).normalized()
	for k in profile.size() - 1:
		for s in sides:
			var quad := [ring.call(k + 1, s), ring.call(k + 1, s + 1), ring.call(k, s + 1), ring.call(k, s)]
			var normals := [normal.call(k + 1, s), normal.call(k + 1, s + 1), normal.call(k, s + 1), normal.call(k, s)]
			if sides <= 6:
				var flat: Vector3 = normal.call(k, s)
				normals = [flat, flat, flat, flat]
			for tri: Array in [[0, 1, 2], [0, 2, 3]]:
				var v: Array = [quad[tri[0]], quad[tri[1]], quad[tri[2]]]
				var n: Array = [normals[tri[0]], normals[tri[1]], normals[tri[2]]]
				if (v[1] - v[0]).cross(v[2] - v[0]).length() < 1e-6:
					continue
				var mid: Vector3 = (n[0] + n[1] + n[2])
				if (v[1] - v[0]).cross(v[2] - v[0]).dot(mid) < 0.0:
					v = [v[0], v[2], v[1]]
					n = [n[0], n[2], n[1]]
				# Front faces wind clockwise seen from outside, as in _face.
				for i: int in [0, 2, 1]:
					tool.add(v[i], n[i], Vector2(float(s) / sides, v[i].y / 4.0), colour)


## One or two chimneys on the ridge of `o`'s pitched roof, a third and two thirds along it.
static func _chimneys(o: Dictionary, pts: PackedVector2Array, pitch: Dictionary, top: float, tool: MeshParts) -> void:
	var along := Vector2.from_angle(float(o.ridge))
	var across := along.orthogonal()
	var u := Vector2(INF, -INF)
	var v := Vector2(INF, -INF)
	for p in pts:
		u = Vector2(minf(u.x, p.dot(along)), maxf(u.y, p.dot(along)))
		v = Vector2(minf(v.x, p.dot(across)), maxf(v.y, p.dot(across)))
	var seed: int = o.get("seed", 0)
	var spots: Array = [0.3, 0.7] if posmod(seed, 3) == 0 else [0.25 + 0.5 * posmod(seed, 2)]
	for f in spots:
		var p := along * lerpf(u.x, u.y, f) + across * (v.x + v.y) / 2.0
		if not Geometry2D.is_point_in_polygon(p, pts):
			continue
		var h := top + _rise_at(pitch, p)
		_prism(tool, p, along * 0.35, across * 0.35, h - 1.2, h + 1.0, CHIMNEY, [])


## A cornice along the top of each wall of `o`: a moulded band CORNICE_OUT proud, its underside in shade.
static func _cornice(points: PackedVector2Array, top: float, tool: MeshParts, colour: Color) -> void:
	for w: Array in _walls(points):
		_ledge(tool, w[0], w[1], w[2], top, CORNICE_HIGH, CORNICE_OUT, colour)


## A band standing `out` proud of the wall a-b (outward `n`), `high` deep down from `top`, running on
## `out` past each end to meet its neighbour round the corner: its face, underside and top.
static func _ledge(tool: MeshParts, a: Vector2, b: Vector2, n: Vector2, top: float, high: float, out: float, colour: Color) -> void:
	var dir := (b - a).normalized()
	a -= dir * out
	b += dir * out
	var lo := top - high
	var fa := a + n * out
	var fb := b + n * out
	var face := Vector3(n.x, 0, n.y)
	_face(tool, [Vector3(fa.x, top, fa.y), Vector3(fb.x, top, fb.y), Vector3(fb.x, lo, fb.y)], face, colour, [])
	_face(tool, [Vector3(fa.x, top, fa.y), Vector3(fb.x, lo, fb.y), Vector3(fa.x, lo, fa.y)], face, colour, [])
	_face(tool, [Vector3(a.x, lo, a.y), Vector3(fb.x, lo, fb.y), Vector3(b.x, lo, b.y)], Vector3.DOWN, colour.darkened(0.3), [])
	_face(tool, [Vector3(a.x, lo, a.y), Vector3(fa.x, lo, fa.y), Vector3(fb.x, lo, fb.y)], Vector3.DOWN, colour.darkened(0.3), [])
	_face(tool, [Vector3(a.x, top, a.y), Vector3(b.x, top, b.y), Vector3(fb.x, top, fb.y)], Vector3.UP, colour, [])
	_face(tool, [Vector3(a.x, top, a.y), Vector3(fb.x, top, fb.y), Vector3(fa.x, top, fa.y)], Vector3.UP, colour, [])


## The material and tint of `o`'s pitched roof: its `roof_colour` over pale clay tiles, or over sheet
## steel when the colour is nearly grey; without one, the look's tiles.
static func _roofing(o: Dictionary) -> Array:
	if not o.has("roof_colour"):
		return [TownBuilder.material(&"roof"), ROOF_COLOURS.get(o.look, Color.WHITE) if o.look == &"church" else Color.WHITE]
	var c: Color = o.roof_colour
	if c.s < SHEET_SATURATION:
		return [IndustryBuilder.material(&"sheet"), c]
	return [TownBuilder.material(&"roof_pale"), c]


## One roof triangle with `normal`, its tile courses running along the eave (across `n`) and falling
## down the slope, `stretch` metres of roof to a metre of ground.
static func _slope(tool: MeshParts, tri: Array[Vector3], normal: Vector3, n: Vector2, stretch: float, colour: Color, faces: Array) -> void:
	if (tri[1] - tri[0]).cross(tri[2] - tri[0]).dot(normal) < 0.0:
		tri = [tri[0], tri[2], tri[1]]
	var eave := n.orthogonal()
	# Front faces wind clockwise seen from outside, as in _face.
	for v: Vector3 in [tri[0], tri[2], tri[1]]:
		var g := Vector2(v.x, v.z)
		tool.add(v, normal, Vector2(g.dot(eave), -g.dot(n) * stretch) * 0.5, colour)
		faces.append(v)


## One triangle into `tool`, turned to face `outward` (its normal leans that way), and into `faces`
## for the collision mesh. UVs are the world XZ times `uv_scale` (the roof tiles' scale by default).
static func _face(tool: MeshParts, tri: Array, outward: Vector3, colour: Color, faces: Array, uv_scale := 0.5) -> void:
	var normal: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
	if normal.dot(outward) < 0.0:
		tri = [tri[0], tri[2], tri[1]]
		normal = -normal
	# Front faces wind clockwise seen from outside: reverse what the cross product calls out.
	for v: Vector3 in [tri[0], tri[2], tri[1]]:
		var uv := Vector2(v.x, v.z) * uv_scale if absf(normal.y) > 0.3 else Vector2(Vector2(v.x, v.z).length(), v.y) * uv_scale
		tool.add(v, normal, uv, colour)
		faces.append(v)


## `o` as plain walls and a flat roof in its far colour.
static func _plain(layout: EstateLayout, o: Dictionary, parts: MeshParts) -> void:
	var points: PackedVector2Array = o.points
	var base := layout.height_at(_middle(points))
	var top: float = base + float(o.height)
	var bottom := base - FOOTING
	var colour: Color = o.get("colour", FAR_COLOURS.get(o.look, Color("c0bab0")))
	for w: Array in _walls(points):
		var a: Vector2 = w[0]
		var b: Vector2 = w[1]
		var n: Vector2 = w[2]
		var right := Vector3.UP.cross(Vector3(n.x, 0, n.y))
		var l := a
		var r := b
		if (b - a).dot(Vector2(right.x, right.z)) < 0.0:
			l = b
			r = a
		TownBuilder.quad(parts, [Vector3(l.x, top, l.y), Vector3(r.x, top, r.y), Vector3(r.x, bottom, r.y), Vector3(l.x, bottom, l.y)], Vector3(n.x, 0, n.y), [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], colour.darkened(0.1 * absf(n.x)))
	var pts := ring(points)
	var roof_colour: Color = o.get("roof_colour", colour.darkened(0.2))
	for t: Dictionary in o.get("towers", []):
		_tower(o, t, base, bottom, colour, parts, parts, parts, [], false)
	var pitch := _planes(o, pts)
	if not pitch.is_empty():
		_pitched(pts, pitch, top, parts, roof_colour, parts, colour, [])
		return
	var tris := Geometry2D.triangulate_polygon(pts)
	for k in range(0, tris.size(), 3):
		var tri := [Vector3(pts[tris[k]].x, top, pts[tris[k]].y), Vector3(pts[tris[k + 1]].x, top, pts[tris[k + 1]].y), Vector3(pts[tris[k + 2]].x, top, pts[tris[k + 2]].y)]
		if (tri[1] - tri[0]).cross(tri[2] - tri[0]).y > 0.0:
			tri = [tri[0], tri[2], tri[1]]
		for v: Vector3 in tri:
			parts.add(v, Vector3.UP, Vector2.ZERO, roof_colour)
