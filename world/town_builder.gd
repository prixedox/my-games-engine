class_name TownBuilder
extends RefCounted
## Old-town buildings: a row of narrow plastered houses under pitched tile roofs, built
## as one body with one mesh, a surface per shared material. A row spec is
## {kind: &"town_row", rect: Rect2, front: Vector2 (unit, ±X or ±Z: the street side),
## seed: int, houses: Array[Dictionary]}; each house is {bays: int, floors: int,
## paint: int (index into PAINTS), style: int (TexGen town style), ground: &"shop",
## &"door" or &"gate", sign: int (row of TexGen.TOWN_SIGNS, or -1), clock: bool (optional)}.
## Houses run left to right as seen from the street.

const BAY := 2.8
const GROUND_FLOOR := 4.2
const FLOOR := 3.4
## How far the roof ridge rises, as a share of the row's depth.
const ROOF_PITCH := 0.32
const CORNICE := Vector2(0.45, 0.35)
## Period plaster colours: ochre, pink, pistachio, sky, cream, salmon, grey.
const PAINTS: Array[Color] = [
	Color("e0b860"), Color("e0a0a0"), Color("b8cc98"), Color("a8c0d8"), Color("ece0b8"),
	Color("e09878"), Color("c0bcb4"),
]
const GROUNDS: Array[StringName] = [&"shop", &"door", &"gate"]
const GLASS := Color("1a2228")
## A lit shop window's glow after dark (material `shop_glass`), and how bright at full night.
const SHOP_GLOW := Color("ffcf8a")
const SHOP_GLOW_ENERGY := 1.1
const WOOD := Color("4a3424")
const STONE := Color("d8d2c4")

static var _facades: Dictionary = {}
static var _row_meshes: Dictionary = {}
static var _materials: Dictionary = {}


## Width of a row of `houses`, in metres.
static func row_length(houses: Array) -> float:
	var total := 0.0
	for h: Dictionary in houses:
		total += h.bays * BAY
	return total


static func wall_height(house: Dictionary) -> float:
	return GROUND_FLOOR + (house.floors - 1) * FLOOR


## The yaw that turns a row's local +Z (its street side) onto `front`.
static func yaw_of(front: Vector2) -> float:
	return atan2(front.x, front.y)


## The row's length along the street and depth back from it.
static func row_size(spec: Dictionary) -> Vector2:
	var r: Rect2 = spec.rect
	return Vector2(r.size.x, r.size.y) if absf(spec.front.y) > 0.5 else Vector2(r.size.y, r.size.x)


## The pavement point `out` metres in front of house `index`'s middle, where its door is.
static func house_front(spec: Dictionary, index: int, out: float) -> Vector3:
	var size := row_size(spec)
	var x := -size.x / 2.0
	for i in index:
		x += spec.houses[i].bays * BAY
	x += spec.houses[index].bays * BAY / 2.0
	var local := Vector3(x, 0, size.y / 2.0 + out)
	var centre: Vector2 = spec.rect.get_center()
	return Vector3(centre.x, 0, centre.y) + local.rotated(Vector3.UP, yaw_of(spec.front))


static func row(spec: Dictionary) -> StaticBody3D:
	var size := row_size(spec)
	var body := StaticBody3D.new()
	body.name = "TownRow"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var centre: Vector2 = spec.rect.get_center()
	body.position = Vector3(centre.x, 0, centre.y)
	body.rotation.y = yaw_of(spec.front)
	var x := -size.x / 2.0
	for h: Dictionary in spec.houses:
		var width: float = h.bays * BAY
		var height := wall_height(h)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(width, height, size.y)
		shape.shape = box
		shape.position = Vector3(x + width / 2.0, height / 2.0, 0)
		body.add_child(shape)
		x += width
	MeshKit.add_mesh(body, "Mesh", row_mesh(spec), Vector3.ZERO)
	# Beyond this the Skyline's plain box stands in.
	MeshKit.show_within(body, BuildingBuilder.DETAIL_RANGE)
	return body


## The row's mesh in its own frame, built once per row and kept: building one costs
## 5-15 ms of GDScript, too much for a streaming step, so WorldBuilder builds them all
## while the city loads and cells only reuse them.
static func row_mesh(spec: Dictionary) -> ArrayMesh:
	var key := "%s:%d" % [spec.rect, spec.seed]
	if not _row_meshes.has(key):
		var size := row_size(spec)
		var tools: Dictionary = {}
		var x := -size.x / 2.0
		var houses: Array = spec.houses
		for i in houses.size():
			var width: float = houses[i].bays * BAY
			var left := wall_height(houses[i - 1]) if i > 0 else 0.0
			var right := wall_height(houses[i + 1]) if i + 1 < houses.size() else 0.0
			_house(tools, houses[i], x, width, size.y, left, right, hash([spec.seed, i]))
			x += width
		_row_meshes[key] = commit(tools)
	return _row_meshes[key]


## One mesh with a surface per material in `tools`.
static func commit(tools: Dictionary) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for mat: Material in tools:
		var parts: MeshParts = tools[mat]
		if not parts.vertices.is_empty():
			parts.commit_to(mesh, mat)
	return mesh


## One house from `x0` along the row, `width` wide, `depth` deep, front at +Z.
static func _house(tools: Dictionary, h: Dictionary, x0: float, width: float, depth: float, left: float, right: float, seed: int) -> void:
	var paint: Color = PAINTS[h.paint % PAINTS.size()]
	var height := wall_height(h)
	var x1 := x0 + width
	var zf := depth / 2.0
	var lit := Vector2(posmod(seed, TexGen.LIT_CELLS), posmod(seed / 7, TexGen.LIT_CELLS))
	var facade := facade_material(h.style)
	# Upper floors front and back: the texture's cells are one bay by one floor, counted
	# from the eaves down so the top floor always gets whole windows.
	for side: float in [1.0, -1.0]:
		var z := zf * side
		var a := Vector3(x0 if side > 0 else x1, height, z)
		var b := Vector3(x1 if side > 0 else x0, height, z)
		var floors_up := (height - GROUND_FLOOR) / FLOOR
		var u := width / BAY / 2.0
		var v := floors_up / 2.0
		quad(tool_for(tools, facade), [a, b, Vector3(b.x, GROUND_FLOOR, z), Vector3(a.x, GROUND_FLOOR, z)],
			Vector3(0, 0, side), [Vector2(0, 0), Vector2(u, 0), Vector2(u, v), Vector2(0, v)], paint,
			[lit / TexGen.LIT_CELLS, (lit + Vector2(u * 2.0, 0)) / TexGen.LIT_CELLS, (lit + Vector2(u * 2.0, v * 2.0)) / TexGen.LIT_CELLS, (lit + Vector2(0, v * 2.0)) / TexGen.LIT_CELLS])
		# Ground floor: rusticated plaster, a shade darker than the floors above.
		quad(tool_for(tools, material(&"plinth")), [Vector3(a.x, GROUND_FLOOR, z), Vector3(b.x, GROUND_FLOOR, z), Vector3(b.x, 0, z), Vector3(a.x, 0, z)],
			Vector3(0, 0, side), [Vector2(0, 0), Vector2(width / 4.0, 0), Vector2(width / 4.0, GROUND_FLOOR / 4.0), Vector2(0, GROUND_FLOOR / 4.0)], paint.darkened(0.08))
	# End walls where a neighbour is lower (or missing), up to the eaves.
	for end: Array in [[x0, left, -1.0], [x1, right, 1.0]]:
		var ex: float = end[0]
		var low: float = end[1]
		if low < height:
			var s: float = end[2]
			var front := Vector3(ex, 0, zf * s)
			var back := Vector3(ex, 0, -zf * s)
			quad(tool_for(tools, material(&"plaster")), [Vector3(ex, height, front.z), Vector3(ex, height, back.z), Vector3(ex, low, back.z), Vector3(ex, low, front.z)],
				Vector3(s, 0, 0), [Vector2(0, 0), Vector2(depth / 4.0, 0), Vector2(depth / 4.0, (height - low) / 4.0), Vector2(0, (height - low) / 4.0)], paint.darkened(0.12))
	var trim := paint.lightened(0.45)
	var trims := tool_for(tools, material(&"trim"))
	cbox(trims, Vector3(width, CORNICE.x, depth + CORNICE.y * 2.0), Vector3(x0 + width / 2.0, height - CORNICE.x, 0), trim)
	cbox(trims, Vector3(width, 0.22, depth + 0.24), Vector3(x0 + width / 2.0, GROUND_FLOOR - 0.22, 0), trim)
	_roof(tools, x0, x1, depth, height, left, right, paint)
	_ground_floor(tools, h, x0, width, zf)


## A pitched roof along the row, eaves over the cornice, gable ends where they show.
static func _roof(tools: Dictionary, x0: float, x1: float, depth: float, height: float, left: float, right: float, paint: Color) -> void:
	var rise := depth * ROOF_PITCH
	var eave := depth / 2.0 + CORNICE.y
	var ridge := height + rise
	var roof := tool_for(tools, material(&"roof"))
	var slope := Vector2(eave, rise).length()
	for side: float in [1.0, -1.0]:
		var n := Vector3(0, eave, side * rise).normalized()
		var a := Vector3(x0 if side > 0 else x1, ridge, 0)
		var b := Vector3(x1 if side > 0 else x0, ridge, 0)
		var u := (x1 - x0) / 2.4
		quad(roof, [a, b, Vector3(b.x, height, eave * side), Vector3(a.x, height, eave * side)], n,
			[Vector2(0, 0), Vector2(u, 0), Vector2(u, slope / 2.4), Vector2(0, slope / 2.4)], Color.WHITE)
	var plaster := tool_for(tools, material(&"plaster"))
	for end: Array in [[x0, left, -1.0], [x1, right, 1.0]]:
		if end[1] < ridge:
			var ex: float = end[0]
			var s: float = end[2]
			tri(plaster, [Vector3(ex, height, eave * s), Vector3(ex, ridge, 0), Vector3(ex, height, -eave * s)], Vector3(s, 0, 0), paint.darkened(0.12))
	# A chimney stack on the ridge of most houses.
	if (x1 - x0) > 6.0:
		cbox(tool_for(tools, material(&"brick")), Vector3(0.7, rise + 1.2, 0.9), Vector3(x0 + (x1 - x0) * 0.3, height + 0.2, 0.6), Color.WHITE)


## Shopfront, front door or carriage gateway, and the house's sign or clock.
static func _ground_floor(tools: Dictionary, h: Dictionary, x0: float, width: float, zf: float) -> void:
	var mid := x0 + width / 2.0
	var glass := tool_for(tools, material(&"glass"))
	var wood := tool_for(tools, material(&"wood"))
	var stone := tool_for(tools, material(&"trim"))
	match h.ground:
		&"shop":
			var w := width - 1.6
			cbox(stone, Vector3(w + 0.3, 2.9, 0.12), Vector3(mid, 0.35, zf + 0.04), STONE)
			cbox(glass, Vector3(w, 2.5, 0.12), Vector3(mid, 0.55, zf + 0.08), GLASS)
			cbox(wood, Vector3(1.0, 2.4, 0.14), Vector3(mid + w / 2.0 - 0.7, 0.0, zf + 0.09), WOOD)
		&"door":
			cbox(stone, Vector3(1.9, 3.0, 0.1), Vector3(mid, 0.0, zf + 0.03), STONE)
			cbox(wood, Vector3(1.4, 2.6, 0.12), Vector3(mid, 0.0, zf + 0.06), WOOD)
			for k in floori(width / BAY):
				var wx := x0 + (k + 0.5) * BAY
				if absf(wx - mid) > 1.6:
					cbox(glass, Vector3(1.1, 1.6, 0.1), Vector3(wx, 1.4, zf + 0.04), GLASS)
		&"gate":
			# A round-headed carriage arch: stone surround, then the dark passage door.
			_arch(stone, mid, zf + 0.03, 3.4, 3.6, STONE)
			_arch(wood, mid, zf + 0.06, 2.8, 3.2, WOOD.darkened(0.3))
	var sign: int = h.get("sign", -1)
	if sign >= 0:
		var neon := TexGen.TOWN_SIGNS[sign] in TexGen.NEON_SIGNS
		# Neon is the gambling hall's advertisement: as wide as the house allows.
		var board_w := minf(width - 0.8, 11.0 if neon else 7.2)
		var board_h := board_w / 8.0
		var mat := material(&"neon") if neon else material(&"signs")
		var top := GROUND_FLOOR - 0.45
		var v0 := float(sign) / 8.0
		var v1 := float(sign + 1) / 8.0
		var z := zf + (0.3 if neon else 0.14)
		quad(tool_for(tools, mat), [Vector3(mid - board_w / 2.0, top, z), Vector3(mid + board_w / 2.0, top, z), Vector3(mid + board_w / 2.0, top - board_h, z), Vector3(mid - board_w / 2.0, top - board_h, z)],
			Vector3.BACK, [Vector2(0, v0), Vector2(1, v0), Vector2(1, v1), Vector2(0, v1)], Color.WHITE)
	if h.get("clock", false):
		var at := Vector3(mid, wall_height(h) + 1.4, zf + CORNICE.y + 0.1)
		_disc(stone, at, 1.1, STONE)
		_disc(tool_for(tools, material(&"glass")), at + Vector3(0, 0, 0.03), 0.95, Color("f0ece0"))
		cbox(wood, Vector3(0.08, 0.8, 0.04), at + Vector3(0, -0.05, 0.06), Color("101010"))
		var hand := Vector3(0.55, 0.07, 0.04)
		cbox(wood, hand, at + Vector3(0.25, -0.03, 0.06), Color("101010"))


## A round-headed opening `w` wide and `top` high, standing on y = 0 at `z`, facing +Z.
static func _arch(st: MeshParts, mid: float, z: float, w: float, top: float, colour: Color) -> void:
	var spring := top - w / 2.0
	quad(st, [Vector3(mid - w / 2.0, spring, z), Vector3(mid + w / 2.0, spring, z), Vector3(mid + w / 2.0, 0, z), Vector3(mid - w / 2.0, 0, z)], Vector3.BACK, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], colour)
	var sides := 10
	for i in sides:
		var a := Vector3(mid, spring, z) + Vector3(cos(PI * i / sides), sin(PI * i / sides), 0) * w / 2.0
		var b := Vector3(mid, spring, z) + Vector3(cos(PI * (i + 1) / sides), sin(PI * (i + 1) / sides), 0) * w / 2.0
		tri(st, [Vector3(mid, spring, z), b, a], Vector3.BACK, colour)


static func _disc(st: MeshParts, centre: Vector3, radius: float, colour: Color) -> void:
	var sides := 16
	for i in sides:
		var a := centre + Vector3(cos(TAU * i / sides), sin(TAU * i / sides), 0) * radius
		var b := centre + Vector3(cos(TAU * (i + 1) / sides), sin(TAU * (i + 1) / sides), 0) * radius
		tri(st, [centre, b, a], Vector3.BACK, colour)


## The MeshParts collecting `mat`'s triangles in `tools` (material -> MeshParts),
## started on first use. These mesh helpers are shared with IndustryBuilder and Skyline.
static func tool_for(tools: Dictionary, mat: Material) -> MeshParts:
	if not tools.has(mat):
		tools[mat] = MeshParts.new()
	return tools[mat]


## A quad from its corners as seen from outside (top left, top right, bottom right,
## bottom left). UV2 is zero unless given, for the lit-window mask.
static func quad(st: MeshParts, c: Array, normal: Vector3, uv: Array, colour: Color, uv2: Array = []) -> void:
	for k: int in [0, 1, 2, 0, 2, 3]:
		st.add(c[k], normal, uv[k], colour, Vector2.ZERO if uv2.is_empty() else uv2[k])


static func tri(st: MeshParts, c: Array, normal: Vector3, colour: Color) -> void:
	for p: Vector3 in c:
		st.add(p, normal, Vector2(p.x + p.z, p.y) / 4.0, colour)


## A box resting on `pos`, all faces `colour`, UVs in quarter metres.
static func cbox(st: MeshParts, size: Vector3, pos: Vector3, colour: Color) -> void:
	var h := size / 2.0
	var mid := pos + Vector3(0, h.y, 0)
	for f: Array in [
		[Vector3.BACK, Vector3.RIGHT, Vector3.UP, h.x, h.y, h.z], [Vector3.FORWARD, Vector3.LEFT, Vector3.UP, h.x, h.y, h.z],
		[Vector3.RIGHT, Vector3.FORWARD, Vector3.UP, h.z, h.y, h.x], [Vector3.LEFT, Vector3.BACK, Vector3.UP, h.z, h.y, h.x],
		[Vector3.UP, Vector3.RIGHT, Vector3.FORWARD, h.x, h.z, h.y], [Vector3.DOWN, Vector3.LEFT, Vector3.FORWARD, h.x, h.z, h.y],
	]:
		var normal: Vector3 = f[0]
		var right: Vector3 = f[1] * f[3]
		var up: Vector3 = f[2] * f[4]
		var c: Vector3 = mid + normal * f[5]
		var w: float = f[3] * 0.5
		var t: float = f[4] * 0.5
		quad(st, [c - right + up, c + right + up, c + right - up, c - right - up], normal, [Vector2(0, 0), Vector2(w, 0), Vector2(w, t), Vector2(0, t)], colour)


## cbox for a wall texture 4 m wide and 8 m tall (TexGen.WALL_TEX_HEIGHT), pinned to the box's foot (its
## bottom edge at v = 1), so the texture's bottom row (grime splashed up a wall) always meets the ground.
static func grounded_box(st: MeshParts, size: Vector3, pos: Vector3, colour: Color) -> void:
	var h := size / 2.0
	var mid := pos + Vector3(0, h.y, 0)
	var top_v := 1.0 - size.y / 8.0
	for f: Array in [
		[Vector3.BACK, Vector3.RIGHT, h.x, h.z], [Vector3.FORWARD, Vector3.LEFT, h.x, h.z],
		[Vector3.RIGHT, Vector3.FORWARD, h.z, h.x], [Vector3.LEFT, Vector3.BACK, h.z, h.x],
	]:
		var normal: Vector3 = f[0]
		var right: Vector3 = f[1] * f[2]
		var up := Vector3(0, h.y, 0)
		var c: Vector3 = mid + normal * f[3]
		var w: float = f[2] * 0.5
		quad(st, [c - right + up, c + right + up, c + right - up, c - right - up], normal, [Vector2(0, top_v), Vector2(w, top_v), Vector2(w, 1.0), Vector2(0, 1.0)], colour)
	quad(st, [mid + Vector3(-h.x, h.y, -h.z), mid + Vector3(h.x, h.y, -h.z), mid + Vector3(h.x, h.y, h.z), mid + Vector3(-h.x, h.y, h.z)], Vector3.UP,
		[Vector2(0, 0), Vector2(h.x * 0.5, 0), Vector2(h.x * 0.5, h.z * 0.5), Vector2(0, h.z * 0.5)], colour)


## The upper-floor material of town `style`, glowing through its lit-window mask at night.
static func facade_material(style: int) -> StandardMaterial3D:
	if not _facades.has(style):
		var mat := TexCache.material(&"town_facade", style)
		mat.vertex_color_is_srgb = true
		mat.emission_texture = TexCache.texture(&"town_facade_lit", 0)
		mat.emission = Color.WHITE
		mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		mat.emission_on_uv2 = true
		_facades[style] = mat
	NightLights.register(_facades[style], 1.0)
	return _facades[style]


## A shared town material: plinth, plaster, roof, brick, signs, neon, or a plain
## vertex-coloured one (trim, glass, wood, anything else).
static func material(kind: StringName) -> StandardMaterial3D:
	if not _materials.has(kind):
		var mat: StandardMaterial3D
		match kind:
			&"plinth": mat = TexCache.material(&"town_plinth", 0)
			&"plaster": mat = TexCache.material(&"concrete", 6)
			&"roof": mat = TexCache.material(&"roof_tiles", 0)
			&"roof_pale": mat = TexCache.material(&"roof_tiles_pale", 0)
			&"brick": mat = TexCache.material(&"brick", 3)
			&"signs":
				mat = TexCache.material(&"town_signs", 0)
				mat.vertex_color_use_as_albedo = false
			&"neon":
				mat = TexCache.material(&"town_signs", 0)
				mat.vertex_color_use_as_albedo = false
				mat.emission_texture = mat.albedo_texture
				mat.emission = Color.WHITE
				mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			&"shop_glass":
				# A shop window: glass by day, a warm glow after dark.
				mat = StandardMaterial3D.new()
				mat.vertex_color_use_as_albedo = true
				mat.roughness = 0.15
				mat.emission = SHOP_GLOW
			_:
				# Plain painted surfaces: trims, glass, wood. Colour rides on the vertices.
				mat = StandardMaterial3D.new()
				mat.vertex_color_use_as_albedo = true
				mat.roughness = 0.15 if kind == &"glass" else 0.8
		mat.vertex_color_is_srgb = true
		_materials[kind] = mat
	if kind == &"neon":
		NightLights.register(_materials[kind], 2.5)
	if kind == &"shop_glass":
		NightLights.register(_materials[kind], SHOP_GLOW_ENERGY)
	return _materials[kind]
