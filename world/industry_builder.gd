class_name IndustryBuilder
extends RefCounted
## Industrial buildings: steel sheds, brick warehouses, the blast furnace and small
## site huts. Specs are {kind, rect: Rect2, height: float, seed: int} plus, for sheds and
## warehouses, `front: Vector2` (the side with the doors, ±X or ±Z; +Z by default),
## `roof: &"gable" or &"saw"` and `sign: int` (row of TexGen.TOWN_SIGNS, -1 for none).

const KINDS: Array[StringName] = [&"shed", &"warehouse", &"furnace", &"hut"]
## Faded paint on the steelworks' sheeting: grey, oxide red, green, blue-grey.
const SHEETING: Array[Color] = [Color("a8aaa8"), Color("a86048"), Color("7a9478"), Color("8898a8")]
const BASE_HEIGHT := 1.4
const DOOR_WIDTH := 5.0
## Sodium-warm light of the night shift behind the glazing, and the furnace's molten glow.
const SHIFT_LIGHT := Color("ffb860")
const SHIFT_ENERGY := 1.4
const MOLTEN := Color("ff7a28")
## The furnace never goes out, so its glow does not wait for dark.
const MOLTEN_ENERGY := 2.2

static var _materials: Dictionary = {}
static var _meshes: Dictionary = {}


static func build(spec: Dictionary) -> StaticBody3D:
	var rect: Rect2 = spec.rect
	var front: Vector2 = spec.get("front", Vector2(0, 1))
	var size := Vector2(rect.size.x, rect.size.y) if absf(front.y) > 0.5 else Vector2(rect.size.y, rect.size.x)
	var height: float = spec.height
	var body := StaticBody3D.new()
	body.name = String(spec.kind).to_pascal_case()
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var centre := rect.get_center()
	body.position = Vector3(centre.x, 0, centre.y)
	body.rotation.y = TownBuilder.yaw_of(front)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(size.x, height, size.y)
	shape.shape = box
	shape.position = Vector3(0, height / 2.0, 0)
	body.add_child(shape)
	MeshKit.add_mesh(body, "Mesh", mesh_for(spec), Vector3.ZERO)
	# Meshes are cached across games, so the shift lights re-register with each build.
	material(&"shift_glass")
	# Beyond this the Skyline's plain box stands in.
	MeshKit.show_within(body, BuildingBuilder.DETAIL_RANGE)
	return body


## Walls of corrugated sheet (or brick for a warehouse) on a concrete base, a glazed band
## under the eaves, roller doors along the front, and a gable or north-light roof.
static func _shed(tools: Dictionary, spec: Dictionary, size: Vector2, height: float, brick: bool) -> void:
	var tint: Color = SHEETING[posmod(spec.seed, SHEETING.size())]
	var walls := TownBuilder.tool_for(tools, material(&"brick" if brick else &"sheet"))
	var base := TownBuilder.tool_for(tools, material(&"concrete"))
	var hx := size.x / 2.0
	var hz := size.y / 2.0
	var wall_colour := Color.WHITE if brick else tint
	# Four walls, each as seen from outside: centre, right, normal.
	for w: Array in [[Vector3(0, 0, hz), Vector3.RIGHT, size.x], [Vector3(0, 0, -hz), Vector3.LEFT, size.x], [Vector3(hx, 0, 0), Vector3.FORWARD, size.y], [Vector3(-hx, 0, 0), Vector3.BACK, size.y]]:
		var c: Vector3 = w[0]
		var r: Vector3 = w[1] * (w[2] / 2.0)
		var n: Vector3 = r.cross(Vector3.UP).normalized()
		var length: float = w[2]
		TownBuilder.quad(walls, [c - r + Vector3.UP * height, c + r + Vector3.UP * height, c + r + Vector3.UP * BASE_HEIGHT, c - r + Vector3.UP * BASE_HEIGHT], n,
			[Vector2(0, 0), Vector2(length / 4.0, 0), Vector2(length / 4.0, (height - BASE_HEIGHT) / 4.0), Vector2(0, (height - BASE_HEIGHT) / 4.0)], wall_colour)
		TownBuilder.quad(base, [c - r + Vector3.UP * BASE_HEIGHT, c + r + Vector3.UP * BASE_HEIGHT, c + r, c - r], n,
			[Vector2(0, 0), Vector2(length / 4.0, 0), Vector2(length / 4.0, BASE_HEIGHT / 4.0), Vector2(0, BASE_HEIGHT / 4.0)], Color.WHITE)
		# A band of grimy wired glass high up each wall; two sheds in three work a night shift.
		var glass := material(&"shift_glass") if posmod(spec.seed, 3) != 0 else TownBuilder.material(&"glass")
		TownBuilder.cbox(TownBuilder.tool_for(tools, glass), Vector3(absf(r.x) * 1.8 + 0.1, 1.4, absf(r.z) * 1.8 + 0.1),
			c + n * 0.02 + Vector3.UP * (height - 2.4), Color("4a5458"))
	var doors := TownBuilder.tool_for(tools, TownBuilder.material(&"wood"))
	var count := maxi(1, floori(size.x / 18.0))
	for i in count:
		var x := -hx + size.x * (i + 0.5) / count
		TownBuilder.cbox(doors, Vector3(DOOR_WIDTH, minf(5.0, height - 3.0), 0.12), Vector3(x, 0, hz + 0.02), Color("5a5e60"))
		TownBuilder.cbox(base, Vector3(DOOR_WIDTH + 0.6, 0.4, 0.3), Vector3(x, minf(5.0, height - 3.0), hz + 0.1), Color.WHITE)
	var sign: int = spec.get("sign", -1)
	if sign >= 0:
		var w := minf(size.x * 0.6, 12.0)
		var top := height - 0.3
		var v0 := float(sign) / 8.0
		TownBuilder.quad(TownBuilder.tool_for(tools, TownBuilder.material(&"signs")), [Vector3(-w / 2.0, top, hz + 0.08), Vector3(w / 2.0, top, hz + 0.08), Vector3(w / 2.0, top - w / 8.0, hz + 0.08), Vector3(-w / 2.0, top - w / 8.0, hz + 0.08)],
			Vector3.BACK, [Vector2(0, v0), Vector2(1, v0), Vector2(1, v0 + 0.125), Vector2(0, v0 + 0.125)], Color.WHITE)
	if spec.get("roof", &"gable") == &"saw":
		_saw_roof(tools, size, height, tint)
	else:
		_gable_roof(tools, size, height, tint)


## A low gable along X over the whole shed, with sheeted gable ends.
static func _gable_roof(tools: Dictionary, size: Vector2, height: float, tint: Color) -> void:
	var roof := TownBuilder.tool_for(tools, material(&"sheet"))
	var hx := size.x / 2.0 + 0.3
	var hz := size.y / 2.0 + 0.4
	var rise := size.y * 0.18
	var ridge := height + rise
	var colour := tint.darkened(0.3)
	var slope := Vector2(hz, rise).length()
	for side: float in [1.0, -1.0]:
		var a := Vector3(-hx * side, ridge, 0)
		var b := Vector3(hx * side, ridge, 0)
		TownBuilder.quad(roof, [a, b, Vector3(b.x, height, hz * side), Vector3(a.x, height, hz * side)], Vector3(0, hz, side * rise).normalized(),
			[Vector2(0, 0), Vector2(size.x / 4.0, 0), Vector2(size.x / 4.0, slope / 4.0), Vector2(0, slope / 4.0)], colour)
	var walls := TownBuilder.tool_for(tools, material(&"sheet"))
	for s: float in [-1.0, 1.0]:
		var x := size.x / 2.0 * s
		TownBuilder.tri(walls, [Vector3(x, height, size.y / 2.0 * s), Vector3(x, ridge, 0), Vector3(x, height, -size.y / 2.0 * s)], Vector3(s, 0, 0), tint)


## A north-light roof: teeth across the shed, each a steep glazed face and a long slope.
static func _saw_roof(tools: Dictionary, size: Vector2, height: float, tint: Color) -> void:
	var roof := TownBuilder.tool_for(tools, material(&"sheet"))
	var glass := TownBuilder.tool_for(tools, TownBuilder.material(&"glass"))
	var teeth := maxi(2, roundi(size.y / 8.0))
	var step := size.y / teeth
	var rise := step * 0.45
	var hx := size.x / 2.0
	for i in teeth:
		var z0 := -size.y / 2.0 + i * step
		var z1 := z0 + step
		# Slope rises from z0 to the crest at z1, then the glazing drops straight back.
		TownBuilder.quad(roof, [Vector3(hx, height + rise, z1), Vector3(-hx, height + rise, z1), Vector3(-hx, height, z0), Vector3(hx, height, z0)],
			Vector3(0, step, -rise).normalized(), [Vector2(0, 0), Vector2(size.x / 4.0, 0), Vector2(size.x / 4.0, step / 4.0), Vector2(0, step / 4.0)], tint.darkened(0.3))
		TownBuilder.quad(glass, [Vector3(-hx, height + rise, z1), Vector3(hx, height + rise, z1), Vector3(hx, height, z1), Vector3(-hx, height, z1)],
			Vector3.BACK, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], Color("5a6468"))
		for s: float in [-1.0, 1.0]:
			TownBuilder.tri(roof, [Vector3(hx * s, height, z1 if s > 0 else z0), Vector3(hx * s, height + rise, z1), Vector3(hx * s, height, z0 if s > 0 else z1)], Vector3(s, 0, 0), tint)


## The building's mesh in its own frame, built once and kept, as TownBuilder.row_mesh
## does and for the same reason: building it costs several milliseconds.
static func mesh_for(spec: Dictionary) -> ArrayMesh:
	var key := "%s:%s:%d" % [spec.kind, spec.rect, spec.seed]
	if not _meshes.has(key):
		var rect: Rect2 = spec.rect
		var front: Vector2 = spec.get("front", Vector2(0, 1))
		var size := Vector2(rect.size.x, rect.size.y) if absf(front.y) > 0.5 else Vector2(rect.size.y, rect.size.x)
		var height: float = spec.height
		var tools: Dictionary = {}
		match spec.kind:
			&"shed": _shed(tools, spec, size, height, false)
			&"warehouse": _shed(tools, spec, size, height, true)
			&"furnace": _furnace(tools, size, height)
			&"hut": _hut(tools, spec, size, height)
		_meshes[key] = TownBuilder.commit(tools)
	return _meshes[key]


## A blast furnace: a riveted shell on a brick base, ringed by a gallery, with its
## downcomer pipe and three domed hot-blast stoves beside it.
static func _furnace(tools: Dictionary, size: Vector2, height: float) -> void:
	var steel := TownBuilder.tool_for(tools, material(&"sheet"))
	var rust := Color("8a5a42")
	var r := minf(size.x, size.y) * 0.18
	_cylinder(steel, Vector3(-size.x * 0.2, 0, 0), r * 1.3, r * 1.3, height * 0.25, rust.darkened(0.2))
	_cylinder(steel, Vector3(-size.x * 0.2, height * 0.25, 0), r * 1.3, r * 0.9, height * 0.6, rust)
	_cylinder(steel, Vector3(-size.x * 0.2, height * 0.85, 0), r * 0.5, r * 0.4, height * 0.15, rust.darkened(0.1))
	_cylinder(steel, Vector3(-size.x * 0.2, height * 0.5, 0), r * 1.6, r * 1.6, 0.3, Color("5a5e60"))
	for i in 3:
		var at := Vector3(size.x * 0.12 + i * r * 1.1, 0, -size.y * 0.25)
		_cylinder(steel, at, r * 0.5, r * 0.5, height * 0.7, Color("8a8a84"))
		_cylinder(steel, at + Vector3(0, height * 0.7, 0), r * 0.5, r * 0.1, r * 0.5, Color("7a7a74"))
	var pipe := TownBuilder.tool_for(tools, material(&"concrete"))
	TownBuilder.cbox(pipe, Vector3(size.x * 0.55, 1.6, 1.6), Vector3(size.x * 0.05, height * 0.82, 0), Color("8a8078"))
	TownBuilder.cbox(pipe, Vector3(size.x, 1.0, size.y), Vector3.ZERO, Color("a09888"))
	# The cast house's tap hole: a band of molten light round the hearth.
	_cylinder(TownBuilder.tool_for(tools, material(&"molten")), Vector3(-size.x * 0.2, height * 0.1, 0), r * 1.32, r * 1.32, 0.8, Color.WHITE)


## A site office: a timber cabin with a lean-to roof, a window and a sign board.
static func _hut(tools: Dictionary, spec: Dictionary, size: Vector2, height: float) -> void:
	var wood := TownBuilder.tool_for(tools, TownBuilder.material(&"wood"))
	TownBuilder.cbox(wood, Vector3(size.x, height, size.y), Vector3.ZERO, Color("8a6a48"))
	TownBuilder.cbox(wood, Vector3(size.x + 0.6, 0.15, size.y + 0.8), Vector3(0, height, 0.2), Color("3a3430"))
	var glass := TownBuilder.tool_for(tools, TownBuilder.material(&"glass"))
	TownBuilder.cbox(glass, Vector3(size.x * 0.4, 1.0, 0.06), Vector3(-size.x * 0.15, 1.0, size.y / 2.0 + 0.02), Color("2a3238"))
	TownBuilder.cbox(wood, Vector3(0.9, 2.0, 0.06), Vector3(size.x * 0.3, 0, size.y / 2.0 + 0.02), Color("5a3a24"))
	var sign: int = spec.get("sign", -1)
	if sign >= 0:
		var w := size.x + 0.4
		var v0 := float(sign) / 8.0
		var z := size.y / 2.0 + 0.5
		TownBuilder.quad(TownBuilder.tool_for(tools, TownBuilder.material(&"signs")), [Vector3(-w / 2.0, height + 1.0, z), Vector3(w / 2.0, height + 1.0, z), Vector3(w / 2.0, height + 1.0 - w / 8.0, z), Vector3(-w / 2.0, height + 1.0 - w / 8.0, z)],
			Vector3.BACK, [Vector2(0, v0), Vector2(1, v0), Vector2(1, v0 + 0.125), Vector2(0, v0 + 0.125)], Color.WHITE)


## An upright tapered cylinder of 12 sides from `base`, `height` tall.
static func _cylinder(st: MeshParts, base: Vector3, r0: float, r1: float, height: float, colour: Color) -> void:
	var sides := 12
	for i in sides:
		var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / sides)
		var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 1) / sides)
		var n := ((a + b) / 2.0).normalized()
		var u0 := float(i) / sides * r0 * TAU / 4.0
		var u1 := float(i + 1) / sides * r0 * TAU / 4.0
		TownBuilder.quad(st, [base + a * r1 + Vector3.UP * height, base + b * r1 + Vector3.UP * height, base + b * r0, base + a * r0], n,
			[Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, height / 4.0), Vector2(u0, height / 4.0)], colour)
		TownBuilder.tri(st, [base + Vector3.UP * height, base + b * r1 + Vector3.UP * height, base + a * r1 + Vector3.UP * height], Vector3.UP, colour)


static func material(kind: StringName) -> StandardMaterial3D:
	if not _materials.has(kind):
		var mat: StandardMaterial3D
		match kind:
			&"shift_glass":
				mat = StandardMaterial3D.new()
				mat.vertex_color_use_as_albedo = true
				mat.roughness = 0.15
				mat.emission = SHIFT_LIGHT
			&"molten":
				mat = StandardMaterial3D.new()
				mat.albedo_color = MOLTEN
				mat.emission_enabled = true
				mat.emission = MOLTEN
				mat.emission_energy_multiplier = MOLTEN_ENERGY
			&"sheet": mat = TexCache.material(&"corrugated", 0)
			&"brick": mat = TexCache.material(&"brick", 5)
			_: mat = TexCache.material(&"concrete", 7)
		mat.vertex_color_is_srgb = true
		if kind in [&"sheet", &"brick", &"concrete"]:
			mat.roughness = 0.75 if kind == &"sheet" else 0.9
		_materials[kind] = mat
	# Every call, as the night list is cleared when a new game builds its city.
	if kind == &"shift_glass":
		NightLights.register(_materials[kind], SHIFT_ENERGY)
	return _materials[kind]
