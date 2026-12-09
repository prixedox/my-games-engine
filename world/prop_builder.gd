class_name PropBuilder
extends RefCounted
## Street furniture from boxes and cylinders; trees from tapered limbs and leaf cards.

const PAINTS: Array[Color] = [Color("b8342a"), Color("d8a72a"), Color("2f5fa8"), Color("3f8a4a")]
const METAL := Color("6a6e70")
const LAMP_CONCRETE := Color("9a978f")
const KIOSK_GREEN := Color("4a6b3f")
const LAMP_LIGHT := Color("ffd9a0")
## The fake light a lamp throws at night: a pool on the ground and a faint cone of
## haze. Added on top of the scene and kept dim, so it never blooms past HDR 1.0.
const POOL_RADIUS := 4.5
const POOL_HEIGHT := 0.15
const POOL_ENERGY := 0.6
const CONE_ENERGY := 0.06
## Street furniture fades out here; trees, kiosks and tram stops shape the skyline for longer.
const SMALL_PROP_RANGE := 120.0
const LARGE_PROP_RANGE := 300.0
const LARGE_PROPS: Array[StringName] = [
	&"tree", &"kiosk", &"tram_stop", &"bus_stop", &"catenary_pole", &"column", &"stack", &"gantry_crane", &"wagon", &"market_stall",
	&"shipping_container", &"baroque_column", &"fountain",
]
## Length of one fence prop along its local X.
const FENCE_PANEL := 4.0
## Fence looks by `seed % 3`: chain-link, precast concrete, sagging chain-link.
const FENCE_LOOKS := 3
const STACK_HEIGHT := 55.0
const CRANE_SPAN := 32.0
const WAGON_LENGTH := 14.0
## Plain one-colour pennants, so none reads as any country's flag.
const FLAG_COLOURS: Array[Color] = [Color("c8302a"), Color("e0b020"), Color("2f5fa8"), Color("3f8a4a"), Color("f0ece0")]
const IRON := Color("2a302c")
const STONE := Color("cfc8b8")
## Weathered sandstone of a baroque column and its statue; a fountain's water.
const SANDSTONE := Color("a39a88")
const STATUE_STONE := Color("aea695")
const WATER := Color("4f6f78")
## The baroque column's pier, from the ground to where its statue stands; the fountain basin's radius
## and rim height.
const BAROQUE_PIER := 5.4
const BASIN_RADIUS := 3.2
const BASIN_HIGH := 0.75
const RUST := Color("7a4a32")
## Tram overhead line: poles this far apart, each carrying the span to the next one
## along its local +X; the arm reaches CATENARY_REACH along -Z to over the track.
const CATENARY_SPACING := 30.0
const CATENARY_REACH := 4.0
const CONTACT_HEIGHT := 5.8
## Road signs a sign prop's seed picks between, by `seed % SIGNS.size()`.
const SIGNS: Array[StringName] = [&"give_way", &"main_road", &"stop"]
const SIGN_RED := Color("b02a24")
const SIGN_YELLOW := Color("e0b020")
const SIGN_WHITE := Color("eeeae0")
const SIGN_BACK := Color("8a8e90")
const BOOTH_CREAM := Color("d8cfa8")
const BOOTH_BLUE := Color("2f4f8a")
const BIN_GREEN := Color("3f5a3a")
const GALVANISED := Color("9a9e9c")
## Awning stripes of the market stalls, one colour per look, alternating with white.
const AWNINGS: Array[Color] = [Color("b8342a"), Color("2f6a9a"), Color("3f7a44")]
## Lettered props carry `text` (a String). A street_plate is a name plate on a post, lettered on both
## faces and running along the prop's X; a shop_board is a fascia board flat on a wall, its back at
## the prop's position and its face to +Z, its bottom BOARD_FROM over the ground. Both are as wide as
## their text needs, in steps of LETTER_STEP.
const LETTERED: Array[StringName] = [&"street_plate", &"shop_board"]
## Street plate looks by `seed % size()`, [face, rim, letters]: blue enamel, white with a red rim.
const PLATE_LOOKS := [[Color("1f4f9a"), Color("eeeae0"), Color("eeeae0")], [Color("eeeae0"), Color("b02a24"), Color("1c1c1c")]]
const PLATE_HIGH := 0.24
const PLATE_AT := 2.3
## Shop board looks by `seed % size()`, [board, letters].
const BOARD_LOOKS := [
	[Color("1f3a6b"), Color("f2ead8")], [Color("6b1f1f"), Color("f2ead8")], [Color("2a2a2a"), Color("e8c060")],
	[Color("1f5a3a"), Color("f2ead8")], [Color("eeeae0"), Color("1c1c1c")], [Color("d8a72a"), Color("1c1c1c")],
]
const BOARD_HIGH := 0.5
const BOARD_FROM := 2.65
const BOARD_DEEP := 0.06
## Letters are this share of a plate's or board's height (the font's full line, accents and all).
const LETTER_FILL := 0.85
const LETTER_STEP := 0.25
const LETTER_FONT_SIZE := 64
const AWNING_WHITE := Color("e8e2d2")
const CRATE_WOOD := Color("9a7448")
## Fruit and vegetables heaped in the crates: oranges, apples, cabbages, lemons, plums.
const PRODUCE: Array[Color] = [Color("e8862a"), Color("b8302a"), Color("8ab04a"), Color("e8cc3a"), Color("5a2a5a")]
## Shirts, sheets and towels on the estate washing lines.
const LAUNDRY: Array[Color] = [Color("e8e4da"), Color("c84a3a"), Color("4a78b8"), Color("e0c050"), Color("7aa86a"), Color("d890a8")]
const WASHING_LOOKS := 4
const TRUNK_RADIUS := 0.22
const RAMP_LENGTH := 7.0
const RAMP_WIDTH := 3.2
const RAMP_ANGLE := deg_to_rad(15.0)
const CROWN_CLUSTERS := 12
## A 40 ft box, length along local X. A prop's optional `tiers` (1..CONTAINER_TIERS, default 1)
## stacks that many; its seed picks the bottom box's colour, and each box above takes another.
const CONTAINER_SIZE := Vector3(12.2, 2.6, 2.44)
const CONTAINER_TIERS := 4
const CONTAINER_COLOURS: Array[Color] = [Color("a8402c"), Color("2f5a96"), Color("3f7448"), Color("8a8c88"), Color("c8742a")]
const CONTAINER_RIBS := 24

static var _lamp_glow: StandardMaterial3D
static var _pool_material: StandardMaterial3D
static var _cone_material: StandardMaterial3D
## "kind:look" -> merged mesh. Merging reads meshes back from the GPU (tens of ms a prop
## while streaming), so each look is merged once and shared.
static var _merged: Dictionary = {}


## The street lamps' bulb material, glowing after dark.
static func lamp_glow() -> StandardMaterial3D:
	if _lamp_glow == null:
		_lamp_glow = StandardMaterial3D.new()
		_lamp_glow.albedo_color = Color("d8d4c8")
		_lamp_glow.emission = LAMP_LIGHT
	NightLights.register(_lamp_glow, 3.0)
	return _lamp_glow


## The material of a lamp's light pool, glowing only after dark.
static func pool_material() -> StandardMaterial3D:
	if _pool_material == null:
		_pool_material = _added_light()
	NightLights.register(_pool_material, POOL_ENERGY)
	return _pool_material


static func cone_material() -> StandardMaterial3D:
	if _cone_material == null:
		_cone_material = _added_light()
	NightLights.register(_cone_material, CONE_ENERGY)
	return _cone_material


## Black and additive, so by day it adds nothing; at night its emission, shaped by
## the radial light_pool texture, is added onto whatever lies behind it.
static func _added_light() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.BLACK
	mat.metallic_specular = 0.0
	mat.roughness = 1.0
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	# Fog would otherwise be added on top as well, lighting the haze at noon.
	mat.disable_fog = true
	mat.disable_receive_shadows = true
	mat.emission = LAMP_LIGHT
	mat.emission_texture = TexCache.texture(&"light_pool", 0)
	mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	return mat


static func build(prop: Dictionary) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = String(prop.kind).to_pascal_case()
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	body.position = Vector3(prop.pos.x, 0, prop.pos.y)
	body.rotation.y = prop.rot
	match prop.kind:
		&"tree": _tree(body, prop.seed)
		&"lamp": _lamp(body)
		&"modern_lamp": _modern_lamp(body)
		&"bus_stop": _bus_stop(body)
		&"bench": _bench(body)
		&"climbing_frame": _climbing_frame(body, _look(prop))
		&"carpet_beater": _carpet_beater(body)
		&"kiosk": _kiosk(body, _look(prop))
		&"tram_stop": _tram_stop(body)
		&"bin": _bin(body)
		&"container_bay": _container_bay(body)
		&"phone_booth": _phone_booth(body)
		&"poster_column": _poster_column(body)
		&"bike_rack": _bike_rack(body)
		&"sign": _sign(body, SIGNS[_look(prop)])
		&"catenary_pole": _catenary_pole(body, _look(prop) == 0)
		&"lantern": _lantern(body)
		&"candelabra": _candelabra(body)
		&"park_bench": _park_bench(body)
		&"column": _column(body)
		&"baroque_column": _baroque_column(body)
		&"fountain": _fountain(body)
		&"stack": _stack(body)
		&"gantry_crane": _gantry_crane(body)
		&"wagon": _wagon(body, _look(prop))
		&"fence": _fence(body, _look(prop))
		&"flag": _flag(body, _look(prop))
		&"price_board": _price_board(body)
		&"buffer_stop": _buffer_stop(body)
		&"scrap": _scrap(body, _look(prop))
		&"market_stall": _market_stall(body, _look(prop))
		&"washing_line": _washing_line(body, _look(prop))
		&"ramp": _ramp(body)
		&"shipping_container": _shipping_container(body, _look(prop))
		&"street_plate": _street_plate(body, _look(prop), lettered_width(prop))
		&"shop_board": _shop_board(body, _look(prop), lettered_width(prop))
		_:
			push_error("PropBuilder.build: unknown prop kind '%s' in %s" % [prop.kind, prop])
	if prop.kind != &"tree":
		var key := "%s:%d:%s" % [prop.kind, _look(prop), lettered_width(prop) if prop.kind in LETTERED else 0.0]
		if _merged.has(key):
			MeshKit.replace_children(body, _merged[key])
		else:
			_merged[key] = MeshKit.merge_children(body).mesh
	if prop.kind in LETTERED:
		_letter(body, prop)
	MeshKit.show_within(body, LARGE_PROP_RANGE if prop.kind in LARGE_PROPS else SMALL_PROP_RANGE)
	return body


## Which of a kind's looks `prop` gets; props with the same kind and look are identical.
static func _look(prop: Dictionary) -> int:
	match prop.kind:
		&"climbing_frame": return prop.seed % PAINTS.size()
		&"kiosk": return posmod(prop.seed, BuildingBuilder.TEXTURE_VARIANTS)
		&"sign": return posmod(prop.seed, SIGNS.size())
		# Seed 1 is the last pole of a line, with no span onwards.
		&"catenary_pole": return posmod(prop.seed, 2)
		&"wagon": return posmod(prop.seed, 2)
		&"fence": return posmod(prop.seed, FENCE_LOOKS)
		&"flag": return posmod(prop.seed, FLAG_COLOURS.size())
		&"scrap": return posmod(prop.seed, 3)
		&"market_stall": return posmod(prop.seed, AWNINGS.size())
		&"washing_line": return posmod(prop.seed, WASHING_LOOKS)
		&"street_plate": return posmod(prop.seed, PLATE_LOOKS.size())
		&"shop_board": return posmod(prop.seed, BOARD_LOOKS.size())
		&"shipping_container":
			var tiers: int = prop.get("tiers", 1)
			if tiers < 1 or tiers > CONTAINER_TIERS:
				push_error("PropBuilder: shipping_container at %s has tiers %d, expected 1..%d" % [prop.pos, tiers, CONTAINER_TIERS])
				tiers = 1
			return posmod(prop.seed, CONTAINER_COLOURS.size()) + CONTAINER_COLOURS.size() * (tiers - 1)
	return 0


static func _cylinder(body: StaticBody3D, name: String, height: float, radius: float, pos: Vector3, mat: Material, collide: bool) -> void:
	var cyl := CylinderMesh.new()
	cyl.height = height
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.radial_segments = 6
	cyl.rings = 1
	cyl.material = mat
	var centre := pos + Vector3(0, height / 2.0, 0)
	MeshKit.add_mesh(body, name, cyl, centre)
	if collide:
		var shape := CollisionShape3D.new()
		var c := CylinderShape3D.new()
		c.height = height
		c.radius = maxf(radius, 0.1)
		shape.shape = c
		shape.position = centre
		body.add_child(shape)


## A solid box that is also a collider.
static func _solid(body: StaticBody3D, name: String, size: Vector3, pos: Vector3, mat: Material) -> void:
	MeshKit.add_box(body, name, size, pos, mat)
	MeshKit.add_box_shape(body, size, pos)


## Tapered trunk and branches, crowned with clusters of crossed leaf cards
## that fill an upright ellipsoid.
static func _tree(body: StaticBody3D, seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var trunk := rng.randf_range(2.4, 3.2)
	var radius := rng.randf_range(2.0, 2.8)
	var half_height := radius * rng.randf_range(0.55, 0.75)
	var centre := Vector3(rng.randf_range(-0.3, 0.3), trunk + half_height, rng.randf_range(-0.3, 0.3))
	var wood := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	limb(wood, Vector3.ZERO, centre + Vector3(0, half_height * 0.6, 0), TRUNK_RADIUS, 0.06)
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in CROWN_CLUSTERS:
		var half := rng.randf_range(1.0, 1.3)
		# Golden-angle spiral spreads the clusters evenly around the crown.
		var y := 1.0 - 2.0 * (i + 0.5) / CROWN_CLUSTERS
		var around := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4 + rng.randf_range(-0.3, 0.3)) * sqrt(1.0 - y * y)
		var dir := around + Vector3(0, y, 0)
		var at := centre + Vector3(dir.x * radius, dir.y * half_height, dir.z * radius) * rng.randf_range(0.55, 0.75)
		at.y = maxf(at.y, trunk + half * 0.6)
		if at.y < centre.y:
			limb(wood, Vector3(0, trunk * rng.randf_range(0.85, 1.0), 0), at, 0.08, 0.03)
		leaf_cards(leaves, at, half, rng.randf() * PI, dir.normalized().lerp(Vector3.UP, 0.3).normalized(), trunk, centre.y + half_height + 1.3)
	wood.generate_normals()
	var trunk_mesh := wood.commit()
	trunk_mesh.surface_set_material(0, bark())
	MeshKit.add_mesh(body, "Trunk", trunk_mesh, Vector3.ZERO)
	var crown := leaves.commit()
	crown.surface_set_material(0, leaf_material(seed % 3))
	MeshKit.add_mesh(body, "Crown", crown, Vector3.ZERO)
	var shape := CollisionShape3D.new()
	var c := CylinderShape3D.new()
	c.height = trunk
	c.radius = TRUNK_RADIUS
	shape.shape = c
	shape.position = Vector3(0, trunk / 2.0, 0)
	body.add_child(shape)


## A tapered six-sided tube from `a` to `b`, UVs in metres.
static func limb(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float) -> void:
	var axis := (b - a).normalized()
	var side := axis.cross(Vector3.FORWARD if absf(axis.y) > 0.9 else Vector3.UP).normalized()
	var length := a.distance_to(b)
	var sides := 6
	for i in sides:
		var quad := []
		for corner: Array in [[i, 0.0], [i + 1, 0.0], [i + 1, 1.0], [i, 1.0]]:
			var around := side.rotated(axis, TAU * corner[0] / sides)
			var t: float = corner[1]
			quad.append([a.lerp(b, t) + around * lerpf(ra, rb, t), Vector2(float(corner[0]) / sides, t * length)])
		for k: int in [0, 2, 1, 0, 3, 2]:
			st.set_uv(quad[k][1])
			st.add_vertex(quad[k][0])


## Three cards crossed through `at`: two upright, one lying flat. They share
## `normal`, pointing out of the crown, so the crown shades as one rounded mass
## and the seams where the cards cross don't show.
static func leaf_cards(st: SurfaceTool, at: Vector3, half: float, yaw: float, normal: Vector3, low: float, high: float, tint := Color.WHITE) -> void:
	var planes := [
		[Vector3.RIGHT.rotated(Vector3.UP, yaw), Vector3.UP],
		[Vector3.BACK.rotated(Vector3.UP, yaw), Vector3.UP],
		[Vector3.RIGHT.rotated(Vector3.UP, yaw + 0.8), Vector3.BACK.rotated(Vector3.UP, yaw + 0.8).rotated(Vector3.RIGHT.rotated(Vector3.UP, yaw + 0.8), 0.3)],
	]
	for plane: Array in planes:
		var u: Vector3 = plane[0] * half
		var v: Vector3 = plane[1] * half
		var corners := [at - u + v, at + u + v, at + u - v, at - u - v]
		var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		for k: int in [0, 1, 2, 0, 2, 3]:
			var p: Vector3 = corners[k]
			# Darker low in the crown, where the leaves shade each other.
			var shade := lerpf(0.65, 1.0, clampf((p.y - low) / (high - low), 0.0, 1.0))
			st.set_color(Color(shade, shade, shade) * tint)
			st.set_normal(normal)
			st.set_uv(uvs[k])
			st.add_vertex(p)


static var _leaf_cache: Dictionary = {}
static var _bark_material: ShaderMaterial


## Leaf cards swaying in the wind; one material per leaf texture, shared by every tree.
static func leaf_material(variant: int) -> ShaderMaterial:
	if not _leaf_cache.has(variant):
		_leaf_cache[variant] = Wind.leaf_material(TexCache.texture(&"leaves", variant))
	return _leaf_cache[variant]


static func bark() -> ShaderMaterial:
	if _bark_material == null:
		_bark_material = Wind.bark_material(TexCache.texture(&"bark", 0))
	return _bark_material


static func _lamp(body: StaticBody3D) -> void:
	_cylinder(body, "Pole", 6.0, 0.1, Vector3.ZERO, MeshKit.flat(LAMP_CONCRETE), true)
	MeshKit.add_box(body, "Arm", Vector3(0.08, 0.08, 1.4), Vector3(0, 5.9, -0.7), MeshKit.flat(METAL))
	MeshKit.add_box(body, "Head", Vector3(0.35, 0.18, 0.6), Vector3(0, 5.75, -1.3), MeshKit.flat(METAL))
	MeshKit.add_box(body, "Bulb", Vector3(0.3, 0.04, 0.5), Vector3(0, 5.72, -1.3), lamp_glow())
	MeshKit.add_mesh(body, "Pool", _light_pool_mesh(), Vector3(0, POOL_HEIGHT, -1.3))
	MeshKit.add_mesh(body, "Cone", _light_cone_mesh(5.6), Vector3(0, 0, -1.3))


## Today's street light: a slim steel pole and a flat LED head on a short bracket, lit at night as
## the estate's lamp is.
static func _modern_lamp(body: StaticBody3D) -> void:
	var steel := MeshKit.flat(Color("4a4e52"))
	_cylinder(body, "Pole", 7.0, 0.07, Vector3.ZERO, steel, true)
	MeshKit.add_box(body, "Arm", Vector3(0.06, 0.06, 0.9), Vector3(0, 6.95, -0.45), steel)
	MeshKit.add_box(body, "Head", Vector3(0.3, 0.07, 0.65), Vector3(0, 6.9, -1.1), steel)
	MeshKit.add_box(body, "Bulb", Vector3(0.24, 0.02, 0.55), Vector3(0, 6.88, -1.1), lamp_glow())
	MeshKit.add_mesh(body, "Pool", _light_pool_mesh(), Vector3(0, POOL_HEIGHT, -1.1))
	MeshKit.add_mesh(body, "Cone", _light_cone_mesh(6.8), Vector3(0, 0, -1.1))


static var _shelter_glass: StandardMaterial3D


## Today's bus shelter, open to +Z where the bus stops: glass back and ends in a steel frame,
## a flat roof, a perch seat, and the stop's sign on a pole at the +X end.
static func _bus_stop(body: StaticBody3D) -> void:
	if _shelter_glass == null:
		_shelter_glass = StandardMaterial3D.new()
		_shelter_glass.albedo_color = Color(0.62, 0.72, 0.76, 0.3)
		_shelter_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_shelter_glass.roughness = 0.05
	var steel := MeshKit.flat(Color("3a3e42"))
	for x: float in [-1.9, 1.9]:
		for z: float in [-0.65, 0.55]:
			_solid(body, "Post", Vector3(0.07, 2.5, 0.07), Vector3(x, 0, z), steel)
	MeshKit.add_box(body, "Roof", Vector3(4.2, 0.12, 1.6), Vector3(0, 2.5, -0.05), steel)
	_solid(body, "Back", Vector3(3.8, 2.0, 0.03), Vector3(0, 0.3, -0.65), _shelter_glass)
	for x: float in [-1.9, 1.9]:
		_solid(body, "End", Vector3(0.03, 2.0, 1.1), Vector3(x, 0.3, -0.1), _shelter_glass)
	_solid(body, "Seat", Vector3(2.2, 0.06, 0.32), Vector3(-0.6, 0.7, -0.45), steel)
	_cylinder(body, "SignPole", 2.8, 0.04, Vector3(2.4, 0, 0.6), steel, true)
	var board := QuadMesh.new()
	board.size = Vector2(0.9, 0.9 / 8.0 * 2.0)
	board.material = _bus_sign_material()
	MeshKit.add_mesh(body, "SignBoard", board, Vector3(2.4, 2.6, 0.65))


static var _bus_sign: StandardMaterial3D


## The BUS STOP row of the modern_signs atlas, on a board seen from the street.
static func _bus_sign_material() -> StandardMaterial3D:
	if _bus_sign == null:
		_bus_sign = TexCache.material(&"modern_signs", 0)
		var rows := float(TexGen.MODERN_SIGNS.size())
		var row := TexGen.MODERN_SIGNS.find("BUS STOP")
		_bus_sign.uv1_scale = Vector3(1, 1.0 / rows, 1)
		_bus_sign.uv1_offset = Vector3(0, row / rows, 0)
		_bus_sign.vertex_color_use_as_albedo = false
		_bus_sign.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _bus_sign


## A flat square facing up whose texture fades to black at POOL_RADIUS.
static func _light_pool_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := POOL_RADIUS
	var corners := [Vector3(-r, 0, -r), Vector3(r, 0, -r), Vector3(r, 0, r), Vector3(-r, 0, r)]
	var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for i: int in [0, 1, 2, 0, 2, 3]:
		st.set_normal(Vector3.UP)
		st.set_uv(uvs[i])
		st.add_vertex(corners[i])
	var mesh := st.commit()
	mesh.surface_set_material(0, pool_material())
	return mesh


## An open cone from the lamp head at `top` down to the pool's rim. Its UVs run from the
## light_pool texture's centre at the head to its dark rim at the ground, so it fades downwards.
static func _light_cone_mesh(top: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 10
	for i in sides:
		var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / sides)
		var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 1) / sides)
		var ring := [a * 0.15 + Vector3.UP * top, b * 0.15 + Vector3.UP * top, b * POOL_RADIUS * 0.7, a * POOL_RADIUS * 0.7]
		var vs := [0.5, 0.5, 1.0, 1.0]
		# Wound so the outside faces the viewer; the inside is culled and never adds twice.
		for k: int in [0, 2, 1, 0, 3, 2]:
			st.set_normal(((ring[k] as Vector3) * Vector3(1, 0, 1)).normalized())
			st.set_uv(Vector2(0.5, vs[k]))
			st.add_vertex(ring[k])
	var mesh := st.commit()
	mesh.surface_set_material(0, cone_material())
	return mesh


static func _bench(body: StaticBody3D) -> void:
	var wood := MeshKit.flat(Color("6b4a2e"))
	_solid(body, "Seat", Vector3(1.8, 0.08, 0.45), Vector3(0, 0.42, 0), wood)
	MeshKit.add_box(body, "Back", Vector3(1.8, 0.35, 0.06), Vector3(0, 0.6, -0.22), wood)
	for x: float in [-0.8, 0.8]:
		MeshKit.add_box(body, "Leg", Vector3(0.08, 0.42, 0.4), Vector3(x, 0, 0), MeshKit.flat(METAL))


## A jump ramp knocked together from scaffold planks on a stack of bricks, rising towards
## local -Z, its low edge flush with the ground.
static func _ramp(body: StaticBody3D) -> void:
	var a := RAMP_ANGLE
	var deck := Vector3(RAMP_WIDTH, 0.25, RAMP_LENGTH)
	var tilt := Basis(Vector3.RIGHT, a)
	var centre := Vector3(0, RAMP_LENGTH / 2.0 * sin(a) - deck.y / 2.0 * cos(a) + 0.02, 0)
	var planks := MeshKit.add_box(body, "Deck", deck, Vector3.ZERO, MeshKit.flat(Color("8a6a42")), Vector2(1.0, 0.25))
	# add_box puts a box's bottom at `pos`; the deck is placed by its centre instead.
	planks.transform = Transform3D(tilt, centre - tilt * Vector3(0, deck.y / 2.0, 0))
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = deck
	shape.shape = box
	shape.transform = Transform3D(tilt, centre)
	body.add_child(shape)
	var lip := RAMP_LENGTH / 2.0 * cos(a)
	var under := RAMP_LENGTH * sin(a) - 0.2
	_solid(body, "Bricks", Vector3(RAMP_WIDTH - 0.4, under, 0.8), Vector3(0, 0, -lip + 0.5), MeshKit.flat(Color("9a4a36")))


## A painted pipe cube (prolézačka): colliders on the posts only, so kids' gaps stay open.
static func _climbing_frame(body: StaticBody3D, look: int) -> void:
	var paint := MeshKit.flat(PAINTS[look])
	var size := Vector3(3.0, 2.0, 2.0)
	for x: float in [-size.x / 2.0, 0.0, size.x / 2.0]:
		for z: float in [-size.z / 2.0, size.z / 2.0]:
			_solid(body, "Post", Vector3(0.07, size.y, 0.07), Vector3(x, 0, z), paint)
	for y: float in [0.7, 1.4, 2.0]:
		for z: float in [-size.z / 2.0, size.z / 2.0]:
			MeshKit.add_box(body, "RailX", Vector3(size.x, 0.06, 0.06), Vector3(0, y, z), paint)
		for x: float in [-size.x / 2.0, 0.0, size.x / 2.0]:
			MeshKit.add_box(body, "RailZ", Vector3(0.06, 0.06, size.z), Vector3(x, y, 0), paint)


## Klepadlo: the frame for beating carpets that stood between every pair of blocks.
static func _carpet_beater(body: StaticBody3D) -> void:
	var metal := MeshKit.flat(METAL)
	for x: float in [-1.5, 1.5]:
		_solid(body, "Post", Vector3(0.08, 1.9, 0.08), Vector3(x, 0, 0), metal)
	MeshKit.add_box(body, "Bar", Vector3(3.1, 0.07, 0.07), Vector3(0, 1.85, 0), metal)


static func _kiosk(body: StaticBody3D, look: int) -> void:
	var size := Vector3(3.0, 2.6, 2.4)
	_solid(body, "Body", size, Vector3.ZERO, MeshKit.flat(KIOSK_GREEN))
	MeshKit.add_box(body, "Window", Vector3(2.2, 1.0, 0.05), Vector3(0, 1.0, size.z / 2.0), MeshKit.flat(BuildingBuilder.GLASS_COLOR))
	MeshKit.add_box(body, "Roof", Vector3(3.4, 0.15, 2.8), Vector3(0, size.y, 0), MeshKit.flat(Color("3a3a3a")))
	var quad := QuadMesh.new()
	quad.size = Vector2(2.8, 0.55)
	var mat := TexCache.material(&"shop_sign", look)
	mat.uv1_scale = Vector3(0.8, 0.25, 1)
	mat.uv1_offset = Vector3(0.1, 0.375, 0)
	quad.material = mat
	MeshKit.add_mesh(body, "Sign", quad, Vector3(0, 2.3, size.z / 2.0 + 0.04))


static func _tram_stop(body: StaticBody3D) -> void:
	var metal := MeshKit.flat(METAL)
	for x: float in [-2.0, 2.0]:
		_solid(body, "Post", Vector3(0.08, 2.4, 0.08), Vector3(x, 0, -0.6), metal)
	MeshKit.add_box(body, "Roof", Vector3(4.4, 0.1, 1.6), Vector3(0, 2.4, 0), MeshKit.flat(Color("4a4f52")))
	_solid(body, "Back", Vector3(4.0, 1.8, 0.05), Vector3(0, 0.4, -0.65), MeshKit.flat(Color("7a8a90")))
	_solid(body, "Seat", Vector3(3.0, 0.06, 0.4), Vector3(0, 0.45, -0.4), MeshKit.flat(Color("6b4a2e")))


## A litter bin: an open basket on a post, as by every bench and stop.
static func _bin(body: StaticBody3D) -> void:
	_cylinder(body, "Post", 1.0, 0.04, Vector3(0, 0, -0.26), MeshKit.flat(METAL), false)
	_cylinder(body, "Basket", 0.55, 0.22, Vector3(0, 0.45, 0), MeshKit.flat(BIN_GREEN), true)
	_cylinder(body, "Rim", 0.04, 0.24, Vector3(0, 1.0, 0), MeshKit.flat(METAL), false)


## A concrete pen for the bins of one stairwell: three galvanised popelnice and a big
## green container, the open side facing +Z where the binmen come.
static func _container_bay(body: StaticBody3D) -> void:
	var concrete := BuildingBuilder.wall_concrete()
	_solid(body, "Back", Vector3(5.0, 1.3, 0.15), Vector3(0, 0, -0.9), concrete)
	for x: float in [-2.45, 2.45]:
		_solid(body, "Side", Vector3(0.15, 1.3, 1.9), Vector3(x, 0, 0), concrete)
	for i in 3:
		var at := Vector3(-1.8 + i * 0.68, 0, -0.35)
		_cylinder(body, "Popelnice", 0.88, 0.29, at, MeshKit.flat(GALVANISED), true)
		_cylinder(body, "Lid", 0.06, 0.31, at + Vector3(0, 0.88, 0), MeshKit.flat(GALVANISED.darkened(0.25)), false)
	_solid(body, "Container", Vector3(1.4, 1.05, 1.1), Vector3(1.4, 0.12, -0.25), MeshKit.flat(Color("3f6a3a")))
	MeshKit.add_box(body, "ContainerLid", Vector3(1.5, 0.08, 1.2), Vector3(1.4, 1.17, -0.25), MeshKit.flat(Color("2f4f2a")))
	for x: float in [0.9, 1.9]:
		MeshKit.add_box(body, "Wheel", Vector3(0.08, 0.14, 0.14), Vector3(x, 0, 0.15), MeshKit.flat(Color("202020")))


## A street phone box: cream frame, blue band, glass on three sides, door at +Z.
static func _phone_booth(body: StaticBody3D) -> void:
	var cream := MeshKit.flat(BOOTH_CREAM)
	var glass := MeshKit.flat(BuildingBuilder.GLASS_COLOR.lightened(0.15))
	MeshKit.add_box_shape(body, Vector3(1.0, 2.3, 1.0), Vector3.ZERO)
	MeshKit.add_box(body, "Floor", Vector3(1.0, 0.1, 1.0), Vector3.ZERO, cream)
	MeshKit.add_box(body, "Roof", Vector3(1.1, 0.12, 1.1), Vector3(0, 2.3, 0), cream)
	MeshKit.add_box(body, "Band", Vector3(1.02, 0.25, 1.02), Vector3(0, 2.05, 0), MeshKit.flat(BOOTH_BLUE))
	for x: float in [-0.47, 0.47]:
		for z: float in [-0.47, 0.47]:
			MeshKit.add_box(body, "Pillar", Vector3(0.07, 1.95, 0.07), Vector3(x, 0.1, z), cream)
	for side: Array in [[Vector3(0.9, 1.5, 0.03), Vector3(0, 0.45, -0.48)], [Vector3(0.03, 1.5, 0.9), Vector3(-0.48, 0.45, 0)], [Vector3(0.03, 1.5, 0.9), Vector3(0.48, 0.45, 0)], [Vector3(0.9, 1.5, 0.03), Vector3(0, 0.45, 0.48)]]:
		MeshKit.add_box(body, "Glass", side[0], side[1], glass)
	MeshKit.add_box(body, "Phone", Vector3(0.3, 0.45, 0.15), Vector3(0, 1.1, -0.4), MeshKit.flat(Color("2a2a2a")))
	MeshKit.add_box(body, "Kick", Vector3(1.0, 0.35, 1.0), Vector3(0, 0.1, 0), cream)


static var _posters_material: StandardMaterial3D


## A round advertising column pasted with bills, under a little green cap.
static func _poster_column(body: StaticBody3D) -> void:
	if _posters_material == null:
		_posters_material = TexCache.material(&"posters", 0, Vector3(2, 1, 1))
		_posters_material.vertex_color_use_as_albedo = false
	var cyl := CylinderMesh.new()
	cyl.height = 2.6
	cyl.top_radius = 0.6
	cyl.bottom_radius = 0.6
	cyl.radial_segments = 12
	cyl.rings = 1
	cyl.material = _posters_material
	MeshKit.add_mesh(body, "Posters", cyl, Vector3(0, 0.3 + 1.3, 0))
	_cylinder(body, "Base", 0.3, 0.66, Vector3.ZERO, BuildingBuilder.wall_concrete(), true)
	var cap := CylinderMesh.new()
	cap.height = 0.45
	cap.top_radius = 0.1
	cap.bottom_radius = 0.72
	cap.radial_segments = 12
	cap.rings = 1
	cap.material = MeshKit.flat(Color("3a5a3a"))
	MeshKit.add_mesh(body, "Cap", cap, Vector3(0, 2.9 + 0.225, 0))
	var shape := CollisionShape3D.new()
	var c := CylinderShape3D.new()
	c.height = 3.1
	c.radius = 0.66
	shape.shape = c
	shape.position = Vector3(0, 1.55, 0)
	body.add_child(shape)


## A low row of bent-pipe hoops to lean a bike's front wheel in.
static func _bike_rack(body: StaticBody3D) -> void:
	var metal := MeshKit.flat(GALVANISED)
	_solid(body, "Rail", Vector3(3.0, 0.05, 0.05), Vector3(0, 0.05, 0), metal)
	for i in 6:
		var x := -1.25 + i * 0.5
		for z: float in [-0.12, 0.12]:
			MeshKit.add_box(body, "Hoop", Vector3(0.03, 0.55, 0.03), Vector3(x, 0, z), metal)
		MeshKit.add_box(body, "Hoop", Vector3(0.03, 0.03, 0.27), Vector3(x, 0.55, 0), metal)


## A traffic sign on a pole, its face towards +Z: the give-way triangle, the yellow
## main-road diamond or the red stop octagon.
static func _sign(body: StaticBody3D, sign: StringName) -> void:
	_cylinder(body, "Pole", 2.6, 0.035, Vector3.ZERO, MeshKit.flat(SIGN_BACK), true)
	var centre := Vector3(0, 2.25, 0.05)
	var outline: PackedVector2Array
	var rim := SIGN_RED
	var face := SIGN_WHITE
	match sign:
		&"give_way":
			outline = _polygon(3, 0.5, -PI / 2.0)
		&"main_road":
			outline = _polygon(4, 0.4, 0.0)
			rim = SIGN_WHITE
			face = SIGN_YELLOW
		&"stop":
			outline = _polygon(8, 0.4, PI / 8.0)
			rim = SIGN_WHITE
			face = SIGN_RED
	_plate(body, "Back", outline, centre, -0.01, MeshKit.flat(SIGN_BACK), true)
	_plate(body, "Rim", outline, centre, 0.0, MeshKit.flat(rim), false)
	var inner := PackedVector2Array()
	for p in outline:
		inner.append(p * 0.72)
	_plate(body, "Face", inner, centre, 0.005, MeshKit.flat(face), false)


## How wide a lettered prop's plate or board is: its text, a margin each end, in LETTER_STEPs.
static func lettered_width(prop: Dictionary) -> float:
	var high := _letter_high(prop.kind)
	var font := ThemeDB.fallback_font
	var text_w := font.get_string_size(prop.get("text", ""), HORIZONTAL_ALIGNMENT_LEFT, -1, LETTER_FONT_SIZE).x
	var metres := text_w * high * LETTER_FILL / font.get_height(LETTER_FONT_SIZE) + high * 0.8
	return maxf(ceilf(metres / LETTER_STEP) * LETTER_STEP, LETTER_STEP * 2.0)


static func _letter_high(kind: StringName) -> float:
	return PLATE_HIGH if kind == &"street_plate" else BOARD_HIGH


## The text of a lettered prop: both faces of a plate, the front of a board.
static func _letter(body: StaticBody3D, prop: Dictionary) -> void:
	var high := _letter_high(prop.kind)
	var look := _look(prop)
	var faces: Array = []
	var ink: Color
	if prop.kind == &"street_plate":
		ink = PLATE_LOOKS[look][2]
		faces = [[Vector3(0, PLATE_AT + high / 2.0, 0.0135), 0.0], [Vector3(0, PLATE_AT + high / 2.0, -0.0135), PI]]
	else:
		ink = BOARD_LOOKS[look][1]
		faces = [[Vector3(0, BOARD_FROM + high / 2.0, BOARD_DEEP + 0.004), 0.0]]
	for f: Array in faces:
		var label := letters(prop.get("text", ""), high, ink)
		label.position = f[0]
		label.rotation.y = f[1]
		body.add_child(label)


## `text` in `ink` on a board `high` tall, facing +Z: the letters fill LETTER_FILL of its height, or
## less when they would run wider than `fit` metres.
static func letters(text: String, high: float, ink: Color, fit := INF) -> Label3D:
	var font := ThemeDB.fallback_font
	var label := Label3D.new()
	label.name = "Letters"
	label.text = text
	label.font_size = LETTER_FONT_SIZE
	label.pixel_size = high * LETTER_FILL / font.get_height(LETTER_FONT_SIZE)
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, LETTER_FONT_SIZE).x * label.pixel_size
	if wide > fit:
		label.pixel_size *= fit / wide
	label.modulate = ink
	label.outline_size = 0
	label.shaded = true
	label.double_sided = false
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	return label


## A street name plate on top of a post, its face proud of its rim on both sides.
static func _street_plate(body: StaticBody3D, look: int, width: float) -> void:
	_cylinder(body, "Post", PLATE_AT - 0.02, 0.03, Vector3.ZERO, MeshKit.flat(SIGN_BACK), true)
	MeshKit.add_box(body, "Rim", Vector3(width + 0.04, PLATE_HIGH + 0.04, 0.016), Vector3(0, PLATE_AT - 0.02, 0), MeshKit.flat(PLATE_LOOKS[look][1]))
	MeshKit.add_box(body, "Face", Vector3(width, PLATE_HIGH, 0.024), Vector3(0, PLATE_AT, 0), MeshKit.flat(PLATE_LOOKS[look][0]))


## A shop's fascia board, its back against the wall.
static func _shop_board(body: StaticBody3D, look: int, width: float) -> void:
	MeshKit.add_box(body, "Board", Vector3(width, BOARD_HIGH, BOARD_DEEP), Vector3(0, BOARD_FROM, BOARD_DEEP / 2.0), MeshKit.flat(BOARD_LOOKS[look][0]))


## A regular polygon of `sides` with corners `radius` from the centre, the first at `start` radians.
static func _polygon(sides: int, radius: float, start: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in sides:
		out.append(Vector2.from_angle(start + TAU * i / sides) * radius)
	return out


## A flat convex plate in the XY plane at `centre` + `z`, facing +Z or, `backwards`, -Z.
static func _plate(body: StaticBody3D, name: String, outline: PackedVector2Array, centre: Vector3, z: float, mat: Material, backwards: bool) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var normal := Vector3.FORWARD if backwards else Vector3.BACK
	for i in range(1, outline.size() - 1):
		var tri := [outline[0], outline[i + 1], outline[i]] if not backwards else [outline[0], outline[i], outline[i + 1]]
		for p: Vector2 in tri:
			st.set_normal(normal)
			st.add_vertex(Vector3(p.x, p.y, z))
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	MeshKit.add_mesh(body, name, mesh, centre)


## A steel tram pole with its bracket arm, and the overhead line to the next pole: a taut
## contact wire under a sagging messenger wire, hung from it by droppers.
static func _catenary_pole(body: StaticBody3D, with_span: bool) -> void:
	var steel := MeshKit.flat(Color("5a6064"))
	var wire := MeshKit.flat(Color("2a2a2a"))
	_cylinder(body, "Pole", 7.4, 0.12, Vector3.ZERO, steel, true)
	MeshKit.add_box(body, "Arm", Vector3(0.08, 0.08, CATENARY_REACH + 0.3), Vector3(0, 6.9, -CATENARY_REACH / 2.0), steel)
	MeshKit.add_box(body, "Stay", Vector3(0.05, 0.05, CATENARY_REACH), Vector3(0, CONTACT_HEIGHT + 0.25, -CATENARY_REACH / 2.0), steel)
	if not with_span:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z := -CATENARY_REACH
	var top := GroundBuilder.TRAM_BED.y
	MeshKit.box_into(st, Vector3(CATENARY_SPACING, 0.025, 0.025), Vector3(CATENARY_SPACING / 2.0, top + CONTACT_HEIGHT, z))
	var pieces := 6
	for i in pieces:
		var a := messenger_height(float(i) / pieces)
		var b := messenger_height(float(i + 1) / pieces)
		var x := CATENARY_SPACING * (i + 0.5) / pieces
		var piece := MeshKit.add_box(body, "Messenger", Vector3(CATENARY_SPACING / pieces + 0.05, 0.025, 0.025), Vector3(x, top + (a + b) / 2.0, z), wire)
		piece.rotation.z = atan2(b - a, CATENARY_SPACING / pieces)
		if i > 0:
			MeshKit.box_into(st, Vector3(0.015, a - CONTACT_HEIGHT, 0.015), Vector3(CATENARY_SPACING * i / pieces, top + CONTACT_HEIGHT, z))
	var mesh := st.commit()
	mesh.surface_set_material(0, wire)
	MeshKit.add_mesh(body, "Contact", mesh, Vector3.ZERO)


## Height of the messenger wire above the rails at `t` (0 to 1) along a span: a parabola
## from the arms down to its lowest point mid-span.
static func messenger_height(t: float) -> float:
	return CONTACT_HEIGHT + 0.9 - 0.5 * 4.0 * t * (1.0 - t)


## An old-town street lantern: a cast-iron post with a four-sided glass lantern on top,
## throwing the same pool of light as the estate's lamps, round its own foot.
static func _lantern(body: StaticBody3D) -> void:
	var iron := MeshKit.flat(IRON)
	_cylinder(body, "Base", 0.9, 0.18, Vector3.ZERO, iron, true)
	_cylinder(body, "Post", 3.6, 0.07, Vector3(0, 0.9, 0), iron, false)
	MeshKit.add_box(body, "Collar", Vector3(0.3, 0.12, 0.3), Vector3(0, 4.4, 0), iron)
	MeshKit.add_box(body, "Glass", Vector3(0.38, 0.55, 0.38), Vector3(0, 4.52, 0), lamp_glow())
	MeshKit.add_box(body, "Cap", Vector3(0.5, 0.1, 0.5), Vector3(0, 5.07, 0), iron)
	MeshKit.add_box(body, "Finial", Vector3(0.12, 0.25, 0.12), Vector3(0, 5.17, 0), iron)
	MeshKit.add_mesh(body, "Pool", _light_pool_mesh(), Vector3(0, POOL_HEIGHT, 0))
	MeshKit.add_mesh(body, "Cone", _light_cone_mesh(4.5), Vector3.ZERO)


## An old square's cast-iron candelabra: a moulded foot, a fluted post, scrolled arms carrying a
## lantern each side and one more on top, all lit at night.
static func _candelabra(body: StaticBody3D) -> void:
	var iron := MeshKit.flat(IRON)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_turn(st, [Vector2(0.26, 0.0), Vector2(0.26, 0.25), Vector2(0.2, 0.35), Vector2(0.15, 0.9), Vector2(0.11, 1.05), Vector2(0.075, 1.15),
		Vector2(0.06, 4.0), Vector2(0.1, 4.1), Vector2(0.06, 4.2), Vector2(0.05, 4.75), Vector2(0.0, 4.75)], 8)
	for side: float in [-1.0, 1.0]:
		# Each arm curls out from the post and up under its lantern.
		_limb_into(st, Vector3(0, 3.95, 0), Vector3(side * 0.45, 4.05, 0), 0.04, 0.035)
		_limb_into(st, Vector3(side * 0.45, 4.05, 0), Vector3(side * 0.62, 4.25, 0), 0.035, 0.03)
		_limb_into(st, Vector3(0, 3.7, 0), Vector3(side * 0.35, 3.85, 0), 0.025, 0.02)
		_limb_into(st, Vector3(side * 0.35, 3.85, 0), Vector3(side * 0.45, 4.05, 0), 0.02, 0.02)
	st.generate_normals()
	MeshKit.add_mesh(body, "Post", st.commit(), Vector3.ZERO).material_override = iron
	var shape := CollisionShape3D.new()
	var c := CylinderShape3D.new()
	c.height = 1.2
	c.radius = 0.26
	shape.shape = c
	shape.position = Vector3(0, 0.6, 0)
	body.add_child(shape)
	for at: Vector3 in [Vector3(-0.62, 4.25, 0), Vector3(0.62, 4.25, 0), Vector3(0, 4.75, 0)]:
		MeshKit.add_box(body, "Glass", Vector3(0.28, 0.42, 0.28), at + Vector3(0, 0.04, 0), lamp_glow())
		MeshKit.add_box(body, "Cap", Vector3(0.38, 0.07, 0.38), at + Vector3(0, 0.46, 0), iron)
		MeshKit.add_box(body, "Finial", Vector3(0.08, 0.16, 0.08), at + Vector3(0, 0.53, 0), iron)
		MeshKit.add_box(body, "Floor", Vector3(0.22, 0.05, 0.22), at, iron)
	MeshKit.add_mesh(body, "Pool", _light_pool_mesh(), Vector3(0, POOL_HEIGHT, 0))
	MeshKit.add_mesh(body, "Cone", _light_cone_mesh(4.3), Vector3.ZERO)


## A park bench: wooden slats on cast-iron ends with arm rests, its seat facing local +Z.
static func _park_bench(body: StaticBody3D) -> void:
	var wood := MeshKit.flat(Color("7a5434"))
	var iron := MeshKit.flat(IRON)
	for k in 3:
		MeshKit.add_box(body, "Slat", Vector3(1.9, 0.04, 0.12), Vector3(0, 0.43, 0.15 - k * 0.15), wood)
	for k in 3:
		var back := MeshKit.add_box(body, "Back", Vector3(1.9, 0.11, 0.035), Vector3.ZERO, wood)
		back.transform = Transform3D(Basis(Vector3.RIGHT, -0.22), Vector3(0, 0.55 + k * 0.15, -0.21 - k * 0.035))
	for x: float in [-0.88, 0.88]:
		MeshKit.add_box(body, "Leg", Vector3(0.06, 0.45, 0.06), Vector3(x, 0, 0.17), iron)
		MeshKit.add_box(body, "Leg", Vector3(0.06, 0.9, 0.06), Vector3(x, 0, -0.2), iron)
		MeshKit.add_box(body, "Arm", Vector3(0.06, 0.05, 0.48), Vector3(x, 0.66, -0.02), iron)
		MeshKit.add_box(body, "Rail", Vector3(0.05, 0.05, 0.4), Vector3(x, 0.38, -0.01), iron)
	MeshKit.add_box_shape(body, Vector3(1.9, 0.45, 0.5), Vector3(0, 0, -0.02))


## A baroque plague column: stepped plinth, balustrade, a tall shaft and a gilded
## figure on a cloud of stone.
static func _column(body: StaticBody3D) -> void:
	var stone := MeshKit.flat(STONE)
	for k in 3:
		var w := 7.0 - k * 1.4
		_solid(body, "Step", Vector3(w, 0.35, w), Vector3(0, k * 0.35, 0), stone)
	for i in 12:
		var a := TAU * i / 12.0
		MeshKit.add_box(body, "Baluster", Vector3(0.18, 0.8, 0.18), Vector3(cos(a) * 3.2, 0.35, sin(a) * 3.2), stone)
	_solid(body, "Pedestal", Vector3(2.4, 2.6, 2.4), Vector3(0, 1.05, 0), stone)
	MeshKit.add_box(body, "Cornice", Vector3(2.8, 0.35, 2.8), Vector3(0, 3.65, 0), stone)
	_cylinder(body, "Shaft", 8.0, 0.55, Vector3(0, 4.0, 0), stone, true)
	MeshKit.add_box(body, "Capital", Vector3(1.6, 0.6, 1.6), Vector3(0, 12.0, 0), stone)
	_cylinder(body, "Cloud", 0.9, 0.9, Vector3(0, 12.6, 0), stone, false)
	var gold := MeshKit.flat(Color("c8a040"))
	_cylinder(body, "Robe", 1.6, 0.35, Vector3(0, 13.5, 0), gold, false)
	MeshKit.add_box(body, "Head", Vector3(0.36, 0.42, 0.36), Vector3(0, 15.1, 0), gold)
	for k in 8:
		MeshKit.add_box(body, "Halo", Vector3(0.08, 0.08, 0.08), Vector3(cos(TAU * k / 8.0) * 0.35, 15.75, sin(TAU * k / 8.0) * 0.35), gold)


## A baroque plague column, the kind a town raised on its square after a plague: two octagonal steps,
## a pier dressed with panels, pilasters and a cornice, and on top the Virgin standing on clouds, hands
## joined, a ring of stars round her head. About 8.5 m tall; you climb its steps, not the pier.
static func _baroque_column(body: StaticBody3D) -> void:
	var stone := MeshKit.flat(SANDSTONE)
	_octagon(body, "Step", 2.7, 0.28, 0.0, stone)
	_octagon(body, "Step", 2.15, 0.28, 0.28, stone)
	var y := 0.56
	_solid(body, "Plinth", Vector3(2.0, 0.55, 2.0), Vector3(0, y, 0), stone)
	_solid(body, "Die", Vector3(1.55, 2.3, 1.55), Vector3(0, y + 0.55, 0), stone)
	var light := MeshKit.flat(SANDSTONE.lightened(0.12))
	for k in 4:
		var out := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 4.0)
		var panel := Vector3(0.08, 1.3, 0.9) if absf(out.x) > 0.5 else Vector3(0.9, 1.3, 0.08)
		MeshKit.add_box(body, "Panel", panel, Vector3(0, y + 1.05, 0) + out * 0.78, light)
		var corner := (out + out.rotated(Vector3.UP, PI / 2.0)) * 0.72
		MeshKit.add_box(body, "Pilaster", Vector3(0.24, 2.3, 0.24), Vector3(0, y + 0.55, 0) + corner, light)
	_solid(body, "Cornice", Vector3(2.0, 0.32, 2.0), Vector3(0, y + 2.85, 0), stone)
	_solid(body, "Upper", Vector3(1.15, 1.6, 1.15), Vector3(0, y + 3.17, 0), stone)
	for k in 4:
		var out := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 4.0)
		# Scrolls leaning in on the upper pier's foot.
		var scroll := limb_mesh(Vector3(0, y + 3.17, 0) + out * 0.75, Vector3(0, y + 3.75, 0) + out * 0.6, 0.15, 0.07)
		MeshKit.add_mesh(body, "Scroll", scroll, Vector3.ZERO).material_override = light
	MeshKit.add_box(body, "Capital", Vector3(1.5, 0.25, 1.5), Vector3(0, BAROQUE_PIER - 0.25, 0), stone)
	MeshKit.add_mesh(body, "Statue", _immaculata(), Vector3(0, BAROQUE_PIER, 0)).material_override = MeshKit.flat(STATUE_STONE)


## The Virgin on her clouds, about 2.9 m, turned from one surface: the clouds a heap of balls, the
## figure a lathe of robe, waist, shoulders and head, the arms limbs to joined hands, the stars small
## blocks round the head.
static func _immaculata() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# Billows heaped round the pier's top, smaller as they climb, a cherub's head or two among them.
	for k in 11:
		var a := TAU * k / 11.0 + rng.randf_range(-0.25, 0.25)
		var reach := rng.randf_range(0.35, 0.6)
		_ball(st, Vector3(cos(a) * reach, rng.randf_range(0.15, 0.45), sin(a) * reach), rng.randf_range(0.18, 0.3))
	_ball(st, Vector3(0, 0.45, 0), 0.38)
	for a: float in [0.6, 2.4]:
		_ball(st, Vector3(cos(a) * 0.62, 0.5, sin(a) * 0.62), 0.12)
	# Robe to the hem, the waist, the chest and shoulders, neck and veiled head.
	# The robe falls in a wide hem over the clouds, its folds hanging from the waist.
	var robe := [Vector2(0.55, 0.55), Vector2(0.52, 0.75), Vector2(0.42, 1.2), Vector2(0.33, 1.7), Vector2(0.24, 2.05), Vector2(0.29, 2.3),
		Vector2(0.28, 2.45), Vector2(0.11, 2.52), Vector2(0.15, 2.6), Vector2(0.16, 2.72), Vector2(0.12, 2.83), Vector2(0.0, 2.87)]
	_turn(st, robe, 12, Vector3(1.0, 1.0, 0.7))
	for k in 7:
		var a := TAU * k / 7.0 + 0.2
		var waist := Vector3(sin(a) * 0.3, 1.85, cos(a) * 0.3 * 0.7)
		var hem := Vector3(sin(a) * 0.55, 0.58, cos(a) * 0.55 * 0.7)
		_limb_into(st, waist, hem, 0.04, 0.09)
	for side: float in [-1.0, 1.0]:
		var shoulder := Vector3(side * 0.25, 2.4, 0.0)
		var elbow := Vector3(side * 0.3, 2.1, 0.16)
		var hands := Vector3(side * 0.04, 2.28, 0.26)
		_limb_into(st, shoulder, elbow, 0.08, 0.07)
		_limb_into(st, elbow, hands, 0.07, 0.05)
	for k in 12:
		var a := TAU * k / 12.0
		var star := Vector3(cos(a) * 0.28, 2.97 + sin(a) * 0.05, sin(a) * 0.28 - 0.05)
		_ball(st, star, 0.045)
	st.generate_normals()
	return st.commit()


## A stone fountain: an octagonal basin of water, a pedestal in its middle carrying an obelisk, and a
## jet from each of the pedestal's faces falling back into the basin. You walk round it, not through.
static func _fountain(body: StaticBody3D) -> void:
	var stone := MeshKit.flat(SANDSTONE)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := BASIN_RADIUS
	_turn(st, [Vector2(r, 0.0), Vector2(r, BASIN_HIGH - 0.12), Vector2(r + 0.12, BASIN_HIGH - 0.05), Vector2(r + 0.06, BASIN_HIGH),
		Vector2(r - 0.4, BASIN_HIGH), Vector2(r - 0.4, 0.2), Vector2(0.0, 0.2)], 8, Vector3.ONE, PI / 8.0)
	st.generate_normals()
	MeshKit.add_mesh(body, "Basin", st.commit(), Vector3.ZERO).material_override = stone
	var water := StandardMaterial3D.new()
	water.albedo_color = WATER
	water.roughness = 0.08
	water.metallic_specular = 0.9
	var pool := SurfaceTool.new()
	pool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_turn(pool, [Vector2(r - 0.38, 0.0), Vector2(0.0, 0.0)], 8, Vector3.ONE, PI / 8.0)
	pool.generate_normals()
	MeshKit.add_mesh(body, "Water", pool.commit(), Vector3(0, BASIN_HIGH - 0.15, 0)).material_override = water
	var shape := CollisionShape3D.new()
	var c := CylinderShape3D.new()
	c.height = BASIN_HIGH
	c.radius = r
	shape.shape = c
	shape.position = Vector3(0, BASIN_HIGH / 2.0, 0)
	body.add_child(shape)
	_solid(body, "Pedestal", Vector3(1.0, 1.3, 1.0), Vector3(0, 0.2, 0), stone)
	MeshKit.add_box(body, "Cap", Vector3(1.2, 0.2, 1.2), Vector3(0, 1.5, 0), stone)
	var spire := SurfaceTool.new()
	spire.begin(Mesh.PRIMITIVE_TRIANGLES)
	_turn(spire, [Vector2(0.42, 0.0), Vector2(0.42, 0.3), Vector2(0.32, 0.3), Vector2(0.22, 3.6), Vector2(0.0, 4.1)], 4, Vector3.ONE, PI / 4.0)
	spire.generate_normals()
	MeshKit.add_mesh(body, "Obelisk", spire.commit(), Vector3(0, 1.7, 0)).material_override = stone
	var jet := StandardMaterial3D.new()
	jet.albedo_color = Color(0.85, 0.92, 0.95, 0.55)
	jet.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	jet.roughness = 0.1
	var jets := SurfaceTool.new()
	jets.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 4:
		var out := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 4.0)
		var from := out * 0.5 + Vector3(0, 1.1, 0)
		var top := out * 0.9 + Vector3(0, 1.2, 0)
		_limb_into(jets, from, top, 0.04, 0.05)
		_limb_into(jets, top, out * 1.4 + Vector3(0, BASIN_HIGH - 0.15, 0), 0.05, 0.08)
	jets.generate_normals()
	MeshKit.add_mesh(body, "Jets", jets.commit(), Vector3.ZERO).material_override = jet


## An octagonal step, `radius` to its corners, `high` tall, its foot at `y`; a collider too.
static func _octagon(body: StaticBody3D, name: String, radius: float, high: float, y: float, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_turn(st, [Vector2(radius, 0.0), Vector2(radius, high), Vector2(0.0, high)], 8, Vector3.ONE, PI / 8.0)
	st.generate_normals()
	MeshKit.add_mesh(body, name, st.commit(), Vector3(0, y, 0)).material_override = mat
	var shape := CollisionShape3D.new()
	var c := CylinderShape3D.new()
	c.height = high
	c.radius = radius * cos(PI / 8.0)
	shape.shape = c
	shape.position = Vector3(0, y + high / 2.0, 0)
	body.add_child(shape)


## `profile` ([radius, height] pairs, top to bottom or bottom to top) turned round the y axis in
## `sides` flat facets, scaled by `squash`, the first facet's corner `turn` round from +x.
static func _turn(st: SurfaceTool, profile: Array, sides: int, squash := Vector3.ONE, turn := 0.0) -> void:
	for i in profile.size() - 1:
		var p: Vector2 = profile[i]
		var q: Vector2 = profile[i + 1]
		for k in sides:
			var a0 := turn + TAU * k / sides
			var a1 := turn + TAU * (k + 1) / sides
			var c := [Vector3(cos(a0) * p.x, p.y, sin(a0) * p.x), Vector3(cos(a1) * p.x, p.y, sin(a1) * p.x),
				Vector3(cos(a1) * q.x, q.y, sin(a1) * q.x), Vector3(cos(a0) * q.x, q.y, sin(a0) * q.x)]
			# The profile runs up the outside and in over the top, so its outward side is to its right;
			# front faces wind clockwise seen from there, against what the cross product calls out.
			var mid := (a0 + a1) / 2.0
			var out := Vector3(cos(mid) * (q.y - p.y), p.x - q.x, sin(mid) * (q.y - p.y))
			for tri: Array in [[c[0], c[1], c[2]], [c[0], c[2], c[3]]]:
				var t: Array = tri.map(func(v: Vector3) -> Vector3: return v * squash)
				var n: Vector3 = (t[1] - t[0]).cross(t[2] - t[0])
				if n.length_squared() < 1e-10:
					continue
				if n.dot(out) < 0.0:
					t = [t[0], t[2], t[1]]
				for v: Vector3 in [t[0], t[2], t[1]]:
					st.add_vertex(v)


## A low-poly ball of `radius` round `at`.
static func _ball(st: SurfaceTool, at: Vector3, radius: float) -> void:
	var profile := []
	for k in 5:
		var a := -PI / 2.0 + PI * k / 4.0
		profile.append(Vector2(cos(a) * radius, sin(a) * radius))
	var ball := SurfaceTool.new()
	ball.begin(Mesh.PRIMITIVE_TRIANGLES)
	_turn(ball, profile, 7)
	st.append_from(ball.commit(), 0, Transform3D(Basis(), at))


## `limb` into `st` with no UVs to match the other parts of a one-surface mesh.
static func _limb_into(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float) -> void:
	var part := SurfaceTool.new()
	part.begin(Mesh.PRIMITIVE_TRIANGLES)
	limb(part, a, b, ra, rb)
	var arrays := part.commit_to_arrays()
	var plain := ArrayMesh.new()
	var only := []
	only.resize(Mesh.ARRAY_MAX)
	only[Mesh.ARRAY_VERTEX] = arrays[Mesh.ARRAY_VERTEX]
	plain.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, only)
	st.append_from(plain, 0, Transform3D())


## A tapered limb from `a` to `b` as a mesh of its own.
static func limb_mesh(a: Vector3, b: Vector3, ra: float, rb: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	limb(st, a, b, ra, rb)
	st.generate_normals()
	return st.commit()


## A steelworks chimney: a tapering concrete shell with soot at the top and the red
## and white bands that warn aircraft.
static func _stack(body: StaticBody3D) -> void:
	_add_tapered(body, "Shell", STACK_HEIGHT, 2.4, 1.5, 0.0, MeshKit.flat(Color("9a958c")))
	for k in 3:
		var y := STACK_HEIGHT - 2.0 - k * 4.0
		var r := lerpf(2.4, 1.5, y / STACK_HEIGHT) + 0.05
		_add_tapered(body, "Band", 2.0, r, r, y - 1.0, MeshKit.flat(SIGN_RED if k % 2 == 0 else SIGN_WHITE))
	_add_tapered(body, "Soot", 0.6, 1.56, 1.56, STACK_HEIGHT, MeshKit.flat(Color("1e1c1a")))
	var shape := CollisionShape3D.new()
	var c := CylinderShape3D.new()
	c.height = STACK_HEIGHT
	c.radius = 2.4
	shape.shape = c
	shape.position = Vector3(0, STACK_HEIGHT / 2.0, 0)
	body.add_child(shape)


## An open tapered tube of `height` standing on `y0`.
static func _add_tapered(body: StaticBody3D, name: String, height: float, bottom: float, top: float, y0: float, mat: Material) -> void:
	var cyl := CylinderMesh.new()
	cyl.height = height
	cyl.bottom_radius = bottom
	cyl.top_radius = top
	cyl.radial_segments = 12
	cyl.rings = 1
	cyl.material = mat
	MeshKit.add_mesh(body, name, cyl, Vector3(0, y0 + height / 2.0, 0))


## A yellow gantry crane spanning CRANE_SPAN along X: legs on rails, a box girder, the
## trolley, the driver's cab and the hook block.
static func _gantry_crane(body: StaticBody3D) -> void:
	var yellow := MeshKit.flat(Color("c8a020"))
	var dark := MeshKit.flat(Color("3a3a38"))
	var height := 14.0
	for x: float in [-CRANE_SPAN / 2.0, CRANE_SPAN / 2.0]:
		for z: float in [-1.2, 1.2]:
			MeshKit.add_box(body, "Leg", Vector3(0.6, height, 0.6), Vector3(x, 0, z), yellow)
		MeshKit.add_box(body, "Brace", Vector3(0.4, 0.4, 3.0), Vector3(x, height * 0.5, 0), yellow)
		MeshKit.add_box_shape(body, Vector3(0.8, height, 3.0), Vector3(x, 0, 0))
		MeshKit.add_box(body, "Bogie", Vector3(1.2, 0.8, 4.0), Vector3(x, 0, 0), dark)
		MeshKit.add_box(body, "Rail", Vector3(0.2, 0.15, 40.0), Vector3(x, 0, 0), MeshKit.flat(METAL))
	MeshKit.add_box(body, "Girder", Vector3(CRANE_SPAN + 6.0, 1.6, 1.4), Vector3(0, height, 0), yellow)
	MeshKit.add_box(body, "Walkway", Vector3(CRANE_SPAN + 6.0, 0.1, 0.8), Vector3(0, height + 1.6, 0.9), dark)
	MeshKit.add_box(body, "Trolley", Vector3(3.0, 1.4, 2.4), Vector3(4.0, height + 1.6, 0), yellow)
	MeshKit.add_box(body, "Cab", Vector3(2.0, 2.0, 2.0), Vector3(-CRANE_SPAN / 2.0 + 3.0, height - 2.0, 1.2), MeshKit.flat(Color("8a8e88")))
	MeshKit.add_box(body, "Cable", Vector3(0.06, 6.0, 0.06), Vector3(4.0, height - 6.0, 0), dark)
	MeshKit.add_box(body, "Hook", Vector3(0.8, 0.9, 0.5), Vector3(4.0, height - 6.9, 0), dark)


## A rusty four-axle freight wagon, open (look 0) or a covered van (look 1), standing on
## a railway bed with its body centred on the track.
static func _wagon(body: StaticBody3D, look: int) -> void:
	var dark := MeshKit.flat(Color("262626"))
	var paint := MeshKit.flat(Color("6a3a2a") if look == 0 else Color("4a5a48"))
	var deck := GroundBuilder.RAIL_BED.y + 1.1
	for x: float in [-4.8, 4.8]:
		MeshKit.add_box(body, "Bogie", Vector3(2.6, 0.7, 2.0), Vector3(x, GroundBuilder.RAIL_BED.y + 0.2, 0), dark)
	MeshKit.add_box(body, "Frame", Vector3(WAGON_LENGTH, 0.3, 2.7), Vector3(0, deck - 0.3, 0), dark)
	if look == 0:
		for side: float in [-1.0, 1.0]:
			MeshKit.add_box(body, "Side", Vector3(WAGON_LENGTH, 1.9, 0.08), Vector3(0, deck, side * 1.38), paint)
			for k in 7:
				MeshKit.add_box(body, "Rib", Vector3(0.12, 1.9, 0.08), Vector3(-6.0 + k * 2.0, deck, side * 1.44), paint)
		for end: float in [-1.0, 1.0]:
			MeshKit.add_box(body, "End", Vector3(0.08, 1.9, 2.8), Vector3(end * WAGON_LENGTH / 2.0, deck, 0), paint)
		MeshKit.add_box(body, "Load", Vector3(WAGON_LENGTH - 0.4, 1.2, 2.6), Vector3(0, deck, 0), MeshKit.flat(Color("2e2a26")))
	else:
		MeshKit.add_box(body, "Van", Vector3(WAGON_LENGTH, 2.6, 2.8), Vector3(0, deck, 0), paint)
		MeshKit.add_box(body, "Roof", Vector3(WAGON_LENGTH + 0.1, 0.25, 2.9), Vector3(0, deck + 2.6, 0), MeshKit.flat(Color("7a7a74")))
		MeshKit.add_box(body, "Door", Vector3(2.6, 2.3, 2.9), Vector3(0, deck + 0.1, 0), MeshKit.flat(Color("3e4a3c")))
	MeshKit.add_box_shape(body, Vector3(WAGON_LENGTH, deck + 1.9 - GroundBuilder.RAIL_BED.y, 2.9), Vector3(0, GroundBuilder.RAIL_BED.y, 0))


static var _chain_material: StandardMaterial3D


## A fence panel along X: chain-link between pipe posts (look 2 sags and leans), or
## precast concrete panels between posts (look 1).
static func _fence(body: StaticBody3D, look: int) -> void:
	var half := FENCE_PANEL / 2.0
	if look == 1:
		var concrete := BuildingBuilder.wall_concrete()
		for x: float in [-half, half]:
			MeshKit.add_box(body, "Post", Vector3(0.22, 2.2, 0.22), Vector3(x, 0, 0), concrete)
		for k in 4:
			MeshKit.add_box(body, "Panel", Vector3(FENCE_PANEL - 0.2, 0.48, 0.07), Vector3(0, k * 0.5, 0), concrete)
		MeshKit.add_box_shape(body, Vector3(FENCE_PANEL, 2.0, 0.25), Vector3.ZERO)
		return
	if _chain_material == null:
		_chain_material = TexCache.material(&"chain_link", 0, Vector3(FENCE_PANEL / 0.5, 2.0 / 0.5, 1))
		_chain_material.vertex_color_use_as_albedo = false
		_chain_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		_chain_material.alpha_scissor_threshold = 0.5
		_chain_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_chain_material.metallic = 0.6
	var pipe := MeshKit.flat(Color("6a6e68"))
	for x: float in [-half, half]:
		var post := MeshKit.add_box(body, "Post", Vector3(0.06, 2.1, 0.06), Vector3(x, 0, 0), pipe)
		if look == 2 and x > 0:
			post.rotation.x = 0.35
	MeshKit.add_box(body, "TopRail", Vector3(FENCE_PANEL, 0.05, 0.05), Vector3(0, 2.0, 0), pipe)
	var mesh := QuadMesh.new()
	mesh.size = Vector2(FENCE_PANEL, 2.0)
	mesh.material = _chain_material
	var net := MeshKit.add_mesh(body, "Net", mesh, Vector3(0, 1.0, 0))
	if look == 2:
		net.rotation.x = 0.25
		net.position = Vector3(0, 0.9, 0.25)
	MeshKit.add_box_shape(body, Vector3(FENCE_PANEL, 2.0, 0.1), Vector3.ZERO)


## A pennant on a pole outside the car bazaar, its cloth flapping in the wind.
static func _flag(body: StaticBody3D, look: int) -> void:
	_cylinder(body, "Pole", 6.5, 0.05, Vector3.ZERO, MeshKit.flat(Color("c8c8c0")), true)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# A long triangle; UV.y runs from the pole (0) to the tip (1) so the tip flaps most.
	var corners := [Vector3(0, 6.4, 0), Vector3(2.2, 5.95, 0), Vector3(0, 5.5, 0)]
	var fly := [0.0, 1.0, 0.0]
	for k in 3:
		st.set_color(FLAG_COLOURS[look])
		st.set_normal(Vector3.BACK)
		st.set_uv(Vector2(0, fly[k]))
		st.add_vertex(corners[k])
	var mesh := st.commit()
	mesh.surface_set_material(0, Wind.cloth_material())
	MeshKit.add_mesh(body, "Cloth", mesh, Vector3.ZERO)


## A white board on legs with a price chalked on, as stood by every car for sale.
static func _price_board(body: StaticBody3D) -> void:
	MeshKit.add_box(body, "Board", Vector3(0.9, 0.6, 0.04), Vector3(0, 0.7, 0), MeshKit.flat(SIGN_WHITE))
	for x: float in [-0.35, 0.35]:
		MeshKit.add_box(body, "Leg", Vector3(0.04, 0.7, 0.04), Vector3(x, 0, 0), MeshKit.flat(Color("4a3424")))
	var ink := MeshKit.flat(Color("1a1a1a"))
	for k in 4:
		MeshKit.add_box(body, "Numeral", Vector3(0.1, 0.22, 0.02), Vector3(-0.27 + k * 0.15, 0.95, 0.03), ink)
	MeshKit.add_box(body, "Line", Vector3(0.7, 0.03, 0.02), Vector3(0, 0.82, 0.03), MeshKit.flat(SIGN_RED))


## A street-market stall of the early 1990s: a striped awning on poles over a plank
## counter heaped with crates of fruit and vegetables, more crates stacked behind.
static func _market_stall(body: StaticBody3D, look: int) -> void:
	var width := 3.2
	var depth := 2.2
	var metal := MeshKit.flat(METAL)
	for x: float in [-width / 2.0 + 0.05, width / 2.0 - 0.05]:
		for z: float in [-depth / 2.0 + 0.05, depth / 2.0 - 0.05]:
			MeshKit.add_box(body, "Pole", Vector3(0.05, 2.3, 0.05), Vector3(x, 0, z), metal)
	var stripe := width / 8.0
	for k in 8:
		var mat := MeshKit.flat(AWNINGS[look] if k % 2 == 0 else AWNING_WHITE)
		var x := -width / 2.0 + stripe * (k + 0.5)
		MeshKit.add_box(body, "Awning", Vector3(stripe, 0.06, depth + 0.4), Vector3(x, 2.3, 0.1), mat)
		MeshKit.add_box(body, "Valance", Vector3(stripe, 0.3, 0.03), Vector3(x, 2.0, depth / 2.0 + 0.3), mat)
	# Above head height, but solid for the camera's spring arm, which would pass up through it and hide the player.
	MeshKit.add_box_shape(body, Vector3(width, 0.2, depth + 0.4), Vector3(0, 2.3, 0.1))
	_solid(body, "Counter", Vector3(width - 0.2, 0.85, 0.8), Vector3(0, 0, depth / 2.0 - 0.45), MeshKit.flat(CRATE_WOOD.darkened(0.25)))
	var wood := MeshKit.flat(CRATE_WOOD)
	for k in 5:
		var at := Vector3(-1.2 + k * 0.6, 0.85, depth / 2.0 - 0.45)
		MeshKit.add_box(body, "Crate", Vector3(0.5, 0.2, 0.6), at, wood)
		MeshKit.add_box(body, "Produce", Vector3(0.44, 0.08, 0.54), at + Vector3(0, 0.2, 0), MeshKit.flat(PRODUCE[(k + look) % PRODUCE.size()]))
	for k in 3:
		MeshKit.add_box(body, "Stacked", Vector3(0.5, 0.3, 0.6), Vector3(-1.0 + k * 0.55, 0.3 * (k % 2), -depth / 2.0 + 0.4), wood)


## The estate's washing line: two T-posts with four lines between them, hung with
## sheets, shirts and towels whose order and colours vary by look.
static func _washing_line(body: StaticBody3D, look: int) -> void:
	var span := 6.0
	var paint := MeshKit.flat(Color("5a6a62"))
	for x: float in [-span / 2.0, span / 2.0]:
		_solid(body, "Post", Vector3(0.08, 1.9, 0.08), Vector3(x, 0, 0), paint)
		MeshKit.add_box(body, "Arm", Vector3(0.06, 0.06, 1.4), Vector3(x, 1.84, 0), paint)
	var rope := MeshKit.flat(Color("d8d4c8"))
	var rng := RandomNumberGenerator.new()
	rng.seed = look
	for line in 4:
		var z := -0.6 + line * 0.4
		MeshKit.add_box(body, "Line", Vector3(span, 0.015, 0.015), Vector3(0, 1.86, z), rope)
		var x := -span / 2.0 + 0.3
		while x < span / 2.0 - 0.6:
			var width := rng.randf_range(0.4, 1.3)
			var drop := rng.randf_range(0.4, 1.0)
			if rng.randf() < 0.7 and x + width < span / 2.0 - 0.2:
				MeshKit.add_box(body, "Laundry", Vector3(width, drop, 0.02), Vector3(x + width / 2.0, 1.86 - drop, z), MeshKit.flat(LAUNDRY[rng.randi() % LAUNDRY.size()]))
			x += width + rng.randf_range(0.1, 0.5)


## The end of a siding: a steel frame with a red and white beam.
static func _buffer_stop(body: StaticBody3D) -> void:
	var steel := MeshKit.flat(Color("4a4a48"))
	for z: float in [-0.75, 0.75]:
		var strut := MeshKit.add_box(body, "Strut", Vector3(1.8, 0.2, 0.2), Vector3(0.6, 0.6, z), steel)
		strut.rotation.z = 0.5
	_solid(body, "Beam", Vector3(0.4, 0.5, 2.6), Vector3(0, 0.8, 0), MeshKit.flat(SIGN_RED))
	MeshKit.add_box(body, "Stripe", Vector3(0.42, 0.16, 0.6), Vector3(0, 0.97, 0), MeshKit.flat(SIGN_WHITE))


## A heap of rusting scrap: girders, drums and plate, in one of three heaps.
static func _scrap(body: StaticBody3D, look: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 40 + look
	var rust := MeshKit.flat(RUST)
	var dark := MeshKit.flat(RUST.darkened(0.4))
	for i in 14:
		var size := Vector3(rng.randf_range(0.3, 3.5), rng.randf_range(0.2, 0.8), rng.randf_range(0.3, 1.5))
		var piece := MeshKit.add_box(body, "Piece", size, Vector3(rng.randf_range(-2.5, 2.5), rng.randf_range(0.0, 1.5), rng.randf_range(-2.0, 2.0)), rust if i % 3 else dark)
		piece.rotation = Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, rng.randf_range(-0.4, 0.4))
	for i in 3:
		_cylinder(body, "Drum", 0.9, 0.3, Vector3(rng.randf_range(-3, 3), 0, rng.randf_range(-2.5, 2.5)), dark, false)
	MeshKit.add_box_shape(body, Vector3(6.0, 1.6, 4.5), Vector3.ZERO)


## Shipping containers stacked `look / colours + 1` high: corrugated sides, the doors with
## their locking bars on the +X end, and one collision box for the whole stack.
static func _shipping_container(body: StaticBody3D, look: int) -> void:
	var n := CONTAINER_COLOURS.size()
	var tiers := look / n + 1
	var size := CONTAINER_SIZE
	var dark := MeshKit.flat(Color("2a2a28"))
	for k in tiers:
		var paint := MeshKit.flat(CONTAINER_COLOURS[(look % n + k * 2) % n])
		var y := k * size.y
		MeshKit.add_box(body, "Box", size, Vector3(0, y, 0), paint)
		var pitch := (size.x - 0.6) / CONTAINER_RIBS
		for side: float in [-1.0, 1.0]:
			for r in CONTAINER_RIBS:
				MeshKit.add_box(body, "Rib", Vector3(pitch * 0.45, size.y - 0.3, 0.06), Vector3(-size.x / 2.0 + 0.3 + (r + 0.5) * pitch, y + 0.15, side * (size.z / 2.0 + 0.03)), paint)
		for bar in 4:
			var z := -size.z / 2.0 + (bar + 0.5) * size.z / 4.0
			MeshKit.add_box(body, "LockBar", Vector3(0.05, size.y - 0.2, 0.05), Vector3(size.x / 2.0 + 0.03, y + 0.1, z), dark)
		MeshKit.add_box(body, "DoorSeam", Vector3(0.04, size.y - 0.1, 0.03), Vector3(size.x / 2.0 + 0.02, y + 0.05, 0), dark)
	MeshKit.add_box_shape(body, Vector3(size.x, size.y * tiers, size.z), Vector3.ZERO)
