class_name BuildingBuilder
extends RefCounted
## Panel blocks and the estate's small buildings, built from boxes.

const FLOOR_HEIGHT := 2.8
const BAY_WIDTH := 3.6
const CHIMNEY_HEIGHT := 40.0
const DOOR_COLOR := Color("3a2e25")
const GLASS_COLOR := Color("1a2026")
const GARAGE_WIDTH := 3.0
const BALCONY_DEPTH := 1.1
const PARAPET_HEIGHT := 0.9
const PLINTH_HEIGHT := 0.7
## Painted balcony fronts: one colour per block, as the estates were done.
const BALCONY_PAINTS: Array[Color] = [Color("c39a4e"), Color("a4553c"), Color("4f7f86"), Color("8a8f52"), Color("d6cdb5")]
## Shop awnings.
const AWNINGS: Array[Color] = [Color("a8322a"), Color("2f5fa8"), Color("3f7a4a"), Color("c08a2a")]
## Distinct textures per kind. Painting one costs ~100 ms in GDScript, so a
## streamed-in block with a new seed would hitch; seeds wrap onto these instead.
const TEXTURE_VARIANTS := 8
## Beyond this many metres from the camera a block is drawn by its impostor.
const DETAIL_RANGE := 250.0

static var _facades: Dictionary = {}
static var _gables: Dictionary = {}
static var _roof: StandardMaterial3D


## A panel block from an EstateLayout block spec.
static func block(spec: Dictionary) -> StaticBody3D:
	var rect: Rect2 = spec.rect
	var height: float = spec.floors * FLOOR_HEIGHT
	var size := Vector3(rect.size.x, height, rect.size.y)
	var body := _static_body("Block", rect, size)
	var along_x := rect.size.x >= rect.size.y
	MeshKit.add_mesh(body, "Body", _block_mesh(spec), Vector3.ZERO)
	var concrete := Vector2(0.25, 0.25)
	_add_parapet(body, size)
	_add_plinth(body, size)
	var balconies := balcony_transforms(size, along_x, spec.seed)
	_add_balconies(body, balconies, spec.seed)
	var motor_offset := Vector3(-size.x / 4.0, height + 0.5, 0) if along_x else Vector3(0, height + 0.5, -size.z / 4.0)
	_add_box(body, "LiftMotor", Vector3(4, 2.5, 4), motor_offset, &"concrete", concrete)
	_add_entrances(body, size, along_x, spec.entrances)
	FacadeLife.add_to_block(body, size, along_x, spec.seed, balconies)
	add_graffiti(body, block_graffiti(size, along_x, spec.entrances, spec.seed))
	MeshKit.show_within(body, DETAIL_RANGE)
	MeshKit.show_within(body.get_node("Life"), FacadeLife.RANGE)
	return body


## The far stand-in for a block: its walls and roof as one box, no collision, no shadow.
static func impostor(spec: Dictionary) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Impostor"
	mi.mesh = _block_mesh(spec)
	var centre: Vector2 = spec.rect.get_center()
	mi.position = Vector3(centre.x, 0, centre.y)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	MeshKit.show_beyond(mi, DETAIL_RANGE)
	return mi


## A block's long-wall material, shared by its detail and its impostor so both light up at night.
static func facade_material(block_seed: int) -> StandardMaterial3D:
	var seed := posmod(block_seed, TEXTURE_VARIANTS)
	if not _facades.has(seed):
		var facade := TexCache.material(&"panel_facade", seed)
		# Lit windows: the same tile layout, glowing where the mask says.
		facade.emission_texture = TexCache.texture(&"panel_facade_lit", seed)
		facade.emission = Color.WHITE
		facade.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		facade.emission_on_uv2 = true
		_facades[seed] = facade
	# Registering again is harmless and re-registers after NightLights.clear().
	NightLights.register(_facades[seed], 1.0)
	return _facades[seed]


static func gable_material(block_seed: int) -> StandardMaterial3D:
	var seed := posmod(block_seed, TEXTURE_VARIANTS)
	if not _gables.has(seed):
		_gables[seed] = TexCache.material(&"panel_side", seed)
	return _gables[seed]


static func _block_mesh(spec: Dictionary) -> ArrayMesh:
	var rect: Rect2 = spec.rect
	var size := Vector3(rect.size.x, spec.floors * FLOOR_HEIGHT, rect.size.y)
	# One facade tile is 2 bays wide and 2 floors tall.
	# One lit-window mask spans LIT_CELLS bays and floors, mapped through UV2.
	var mesh := MeshKit.box(size, Vector2(1.0 / (2.0 * BAY_WIDTH), 1.0 / (2.0 * FLOOR_HEIGHT)), true,
		Vector2(1.0 / (TexGen.LIT_CELLS * BAY_WIDTH), 1.0 / (TexGen.LIT_CELLS * FLOOR_HEIGHT)))
	var along_x := rect.size.x >= rect.size.y
	var facade := facade_material(spec.seed)
	var gable := gable_material(spec.seed)
	mesh.surface_set_material(MeshKit.Surface.Z_FACES, facade if along_x else gable)
	mesh.surface_set_material(MeshKit.Surface.X_FACES, gable if along_x else facade)
	if _roof == null:
		_roof = TexCache.material(&"concrete", 0)
	mesh.surface_set_material(MeshKit.Surface.Y_FACES, _roof)
	return mesh


## A small building (shop, pub, herna, garage_row, boiler_house) from a building spec;
## old-town rows go to TownBuilder, industrial kinds to IndustryBuilder, today's to ModernBuilder
## and the football ground to StadiumBuilder.
## A boiler_house spec also carries `chimney: Vector2` in layout coordinates.
static func building(spec: Dictionary) -> StaticBody3D:
	if spec.kind == &"town_row":
		return TownBuilder.row(spec)
	if spec.kind in IndustryBuilder.KINDS:
		return IndustryBuilder.build(spec)
	if spec.kind in ModernBuilder.KINDS:
		return ModernBuilder.build(spec)
	if spec.kind in StadiumBuilder.KINDS:
		return StadiumBuilder.build(spec)
	var rect: Rect2 = spec.rect
	var size := Vector3(rect.size.x, spec.height, rect.size.y)
	var body := _static_body(String(spec.kind).to_pascal_case(), rect, size)
	var tex_seed := posmod(spec.seed, TEXTURE_VARIANTS)
	match spec.kind:
		&"shop", &"pub", &"herna":
			var mesh := MeshKit.box(size, Vector2(0.25, 0.25))
			_set_all(mesh, TexCache.material(&"concrete", tex_seed))
			MeshKit.add_mesh(body, "Body", mesh, Vector3.ZERO)
			_add_flat_box(body, "WindowFrame", Vector3(size.x * 0.8 + 0.2, 1.8, 0.06), Vector3(0, 1.0, size.z / 2.0), Color("8a8478"))
			_add_flat_box(body, "Windows", Vector3(size.x * 0.8, 1.6, 0.08), Vector3(0, 1.1, size.z / 2.0), GLASS_COLOR)
			_add_flat_box(body, "Door", Vector3(1.4, 2.2, 0.1), Vector3(size.x * 0.3, 0, size.z / 2.0), DOOR_COLOR)
			_add_sign(body, tex_seed, Vector3(0, size.y - 0.9, size.z / 2.0 + 0.05))
			var awning := MeshKit.add_box(body, "Awning", Vector3(size.x * 0.85, 0.08, 1.3), Vector3(0, 2.9, size.z / 2.0 + 0.62), MeshKit.flat(AWNINGS[spec.seed % AWNINGS.size()]))
			awning.rotation.x = 0.3
			# Above head height, but solid for the camera's spring arm, which would slip under it.
			MeshKit.add_box_shape(body, Vector3(size.x * 0.85, 0.35, 1.4), Vector3(0, 2.7, size.z / 2.0 + 0.62))
			_add_cornice(body, size)
		&"garage_row":
			var mesh := MeshKit.box(size, Vector2(1.0 / GARAGE_WIDTH, 1.0 / size.y))
			mesh.surface_set_material(MeshKit.Surface.Z_FACES, TexCache.material(&"garage_door", tex_seed))
			mesh.surface_set_material(MeshKit.Surface.X_FACES, TexCache.material(&"concrete", tex_seed))
			mesh.surface_set_material(MeshKit.Surface.Y_FACES, TexCache.material(&"concrete", tex_seed))
			MeshKit.add_mesh(body, "Body", mesh, Vector3.ZERO)
			# Roof slab overhanging the doors, as on every garage row.
			MeshKit.add_box(body, "Roof", Vector3(size.x + 0.3, 0.2, size.z + 0.8), Vector3(0, size.y, 0.3), _concrete(3))
			_add_garage_pillars(body, size)
			add_graffiti(body, garage_graffiti(size, spec.seed))
		&"boiler_house":
			var mesh := MeshKit.box(size, Vector2(0.25, 0.25))
			_set_all(mesh, TexCache.material(&"brick", tex_seed))
			MeshKit.add_mesh(body, "Body", mesh, Vector3.ZERO)
			_add_cornice(body, size)
			_add_chimney(body, spec.chimney - rect.get_center())
		_:
			push_error("BuildingBuilder.building: unknown kind '%s' in %s; expected shop, pub, herna, garage_row or boiler_house" % [spec.kind, spec])
	return body


static func _static_body(name: String, rect: Rect2, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = name
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var centre := rect.get_center()
	body.position = Vector3(centre.x, 0, centre.y)
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = Vector3(0, size.y / 2.0, 0)
	body.add_child(shape)
	return body


static func _set_all(mesh: ArrayMesh, mat: Material) -> void:
	for i in mesh.get_surface_count():
		mesh.surface_set_material(i, mat)


static func _add_box(parent: Node3D, name: String, size: Vector3, pos: Vector3, kind: StringName, uvpm: Vector2) -> void:
	MeshKit.add_box(parent, name, size, pos, TexCache.material(kind, 0), uvpm)


static func _add_flat_box(parent: Node3D, name: String, size: Vector3, pos: Vector3, color: Color) -> void:
	MeshKit.add_box(parent, name, size, pos, MeshKit.flat(color))


## Attika: a low wall round the flat roof, instead of a lid.
## Concrete posts between the doors, on the seams where the door texture repeats.
static func _add_garage_pillars(body: Node3D, size: Vector3) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in floori(size.x / GARAGE_WIDTH) + 1:
		MeshKit.box_into(st, Vector3(0.4, size.y, 0.16), Vector3(-size.x / 2.0 + i * GARAGE_WIDTH, 0, size.z / 2.0))
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, _concrete(3))
	MeshKit.add_mesh(body, "Pillars", mesh, Vector3.ZERO)


## A concrete band round the top of a low building.
static func _add_cornice(body: Node3D, size: Vector3) -> void:
	MeshKit.add_box(body, "Cornice", Vector3(size.x + 0.3, 0.4, size.z + 0.3), Vector3(0, size.y - 0.1, 0), _concrete(4))


static func _add_parapet(body: Node3D, size: Vector3) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var t := 0.3
	var top := Vector3(0, size.y, 0)
	MeshKit.box_into(st, Vector3(size.x + 0.2, PARAPET_HEIGHT, t), top + Vector3(0, 0, size.z / 2.0 - t / 2.0 + 0.1))
	MeshKit.box_into(st, Vector3(size.x + 0.2, PARAPET_HEIGHT, t), top - Vector3(0, 0, size.z / 2.0 - t / 2.0 + 0.1))
	MeshKit.box_into(st, Vector3(t, PARAPET_HEIGHT, size.z), top + Vector3(size.x / 2.0 - t / 2.0 + 0.1, 0, 0))
	MeshKit.box_into(st, Vector3(t, PARAPET_HEIGHT, size.z), top - Vector3(size.x / 2.0 - t / 2.0 + 0.1, 0, 0))
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, _concrete(1))
	MeshKit.add_mesh(body, "Roof", mesh, Vector3.ZERO)


## A darker base course standing slightly proud of the panels.
static func _add_plinth(body: Node3D, size: Vector3) -> void:
	MeshKit.add_box(body, "Plinth", Vector3(size.x + 0.12, PLINTH_HEIGHT, size.z + 0.12), Vector3.ZERO, MeshKit.flat(Color("6f6b63")))


## One shared balcony mesh drawn as a MultiMesh on `balcony_transforms`:
## building hundreds of boxes per block in GDScript hitched streaming.
static func _add_balconies(body: Node3D, transforms: Array[Transform3D], seed: int) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _balcony(seed % BALCONY_PAINTS.size())
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Balconies"
	mmi.multimesh = mm
	body.add_child(mmi)


## Where each balcony stands on a block of `size`: on the wall, facing out.
## Columns run up both facades from the first floor, on every bay the block's
## pattern picks, centred on the bay so each frames the window painted there.
static func balcony_transforms(size: Vector3, along_x: bool, seed: int) -> Array[Transform3D]:
	var length := size.x if along_x else size.z
	var depth := size.z if along_x else size.x
	var floors := roundi(size.y / FLOOR_HEIGHT)
	var period := 3 + seed % 2
	var out: Array[Transform3D] = []
	# Each facade's texture starts at the left edge as seen from outside: +Z and -X
	# faces count bays from low X or Z, the other two from high.
	for side: float in [1.0, -1.0]:
		var yaw := (0.0 if side > 0.0 else PI) if along_x else (PI / 2.0 if side > 0.0 else -PI / 2.0)
		for bay in floori(length / BAY_WIDTH):
			if bay % period != seed % period:
				continue
			var along := side * (-length / 2.0 + (bay + 0.5) * BAY_WIDTH)
			if not along_x:
				along = -along
			for f in range(1, floors):
				var at := Vector3(along, f * FLOOR_HEIGHT, side * depth / 2.0) if along_x else Vector3(side * depth / 2.0, f * FLOOR_HEIGHT, along)
				out.append(Transform3D(Basis(Vector3.UP, yaw), at))
	return out


static var _balconies: Dictionary = {}


## One balcony standing on its wall at the origin and facing +Z: slab, front and cheeks.
static func _balcony(paint: int) -> ArrayMesh:
	if not _balconies.has(paint):
		var width := BAY_WIDTH - 0.3
		var slab := SurfaceTool.new()
		slab.begin(Mesh.PRIMITIVE_TRIANGLES)
		MeshKit.box_into(slab, Vector3(width, 0.15, BALCONY_DEPTH), Vector3(0, 0, BALCONY_DEPTH / 2.0))
		var front := SurfaceTool.new()
		front.begin(Mesh.PRIMITIVE_TRIANGLES)
		MeshKit.box_into(front, Vector3(width, 1.0, 0.08), Vector3(0, 0.15, BALCONY_DEPTH - 0.04))
		for end: float in [-1.0, 1.0]:
			MeshKit.box_into(front, Vector3(0.08, 1.0, BALCONY_DEPTH), Vector3(end * (width / 2.0 - 0.04), 0.15, BALCONY_DEPTH / 2.0))
		var mesh := slab.commit()
		front.commit(mesh)
		mesh.surface_set_material(0, _concrete(2))
		mesh.surface_set_material(1, MeshKit.flat(BALCONY_PAINTS[paint]))
		_balconies[paint] = mesh
	return _balconies[paint]


static var _concrete_cache: Dictionary = {}


## The weathered concrete of low walls and plinths, shared with street furniture.
static func wall_concrete() -> StandardMaterial3D:
	return _concrete(3)


static func _concrete(seed: int) -> StandardMaterial3D:
	if not _concrete_cache.has(seed):
		_concrete_cache[seed] = TexCache.material(&"concrete", seed)
	return _concrete_cache[seed]


static func _add_entrances(body: Node3D, size: Vector3, along_x: bool, count: int) -> void:
	var length := size.x if along_x else size.z
	for i in count:
		var offset := -length / 2.0 + length * (i + 0.5) / count
		var face := Vector3(offset, 0, size.z / 2.0) if along_x else Vector3(size.x / 2.0, 0, offset)
		var out := Vector3(0, 0, 0.8) if along_x else Vector3(0.8, 0, 0)
		var canopy := Vector3(3.2, 0.2, 1.6) if along_x else Vector3(1.6, 0.2, 3.2)
		var door := Vector3(1.6, 2.2, 0.1) if along_x else Vector3(0.1, 2.2, 1.6)
		_add_box(body, "Canopy%d" % i, canopy, face + out + Vector3(0, 2.6, 0), &"concrete", Vector2(0.25, 0.25))
		_add_flat_box(body, "Door%d" % i, door, face + out * 0.1, DOOR_COLOR)
		# House notice board beside the door, and the bulb that lights the step at night.
		var beside := Vector3(1.5, 0, 0) if along_x else Vector3(0, 0, -1.5)
		var frame := Vector3(0.95, 1.15, 0.05) if along_x else Vector3(0.05, 1.15, 0.95)
		var board := Vector3(0.8, 1.0, 0.05) if along_x else Vector3(0.05, 1.0, 0.8)
		_add_flat_box(body, "BoardFrame%d" % i, frame, face + beside + out * 0.04 + Vector3(0, 1.05, 0), Color("6a6e70"))
		_add_flat_box(body, "Board%d" % i, board, face + beside + out * 0.07 + Vector3(0, 1.12, 0), Color("c8c0a0"))
		MeshKit.add_box(body, "DoorLight%d" % i, Vector3(0.3, 0.08, 0.3), face + out * 0.6 + Vector3(0, 2.52, 0), PropBuilder.lamp_glow())


const GRAFFITI_PER_BLOCK := 5
const GRAFFITI_DOOR_SHARE := 0.45
static var _graffiti_material: StandardMaterial3D


## Tags sprayed along a block's ground floor, on both long walls, clear of the doors.
## Each is {centre: Vector3, normal: Vector3, width: float, tag: int}; tags are twice as
## wide as tall, `tag` indexes TexGen's graffiti atlas.
static func block_graffiti(size: Vector3, along_x: bool, entrances: int, seed: int) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed, &"graffiti"])
	var length := size.x if along_x else size.z
	var depth := size.z if along_x else size.x
	var out: Array[Dictionary] = []
	for attempt in GRAFFITI_PER_BLOCK * 4:
		if out.size() >= GRAFFITI_PER_BLOCK:
			break
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var width := rng.randf_range(2.2, 3.4)
		var along := rng.randf_range(-length / 2.0 + width, length / 2.0 - width)
		var tag := rng.randi() % (TexGen.GRAFFITI_COLUMNS * TexGen.GRAFFITI_ROWS)
		var by_door := false
		for i in entrances:
			by_door = by_door or absf(along - (-length / 2.0 + length * (i + 0.5) / entrances)) < 2.6 + width / 2.0
		if side > 0.0 and by_door:
			continue
		var normal := Vector3(0, 0, side) if along_x else Vector3(side, 0, 0)
		var centre := normal * (depth / 2.0 + 0.02) + (Vector3(along, 0, 0) if along_x else Vector3(0, 0, along))
		out.append({centre = centre + Vector3(0, PLINTH_HEIGHT + 0.15 + width / 4.0, 0), normal = normal, width = width, tag = tag})
	return out


## Tags on some of a garage row's doors, facing +Z.
static func garage_graffiti(size: Vector3, seed: int) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed, &"garage_graffiti"])
	var out: Array[Dictionary] = []
	for i in floori(size.x / GARAGE_WIDTH):
		var roll := rng.randf()
		var width := rng.randf_range(2.0, 2.6)
		var x := -size.x / 2.0 + (i + 0.5) * GARAGE_WIDTH + rng.randf_range(-0.2, 0.2)
		var tag := rng.randi() % (TexGen.GRAFFITI_COLUMNS * TexGen.GRAFFITI_ROWS)
		if roll < GRAFFITI_DOOR_SHARE:
			out.append({centre = Vector3(x, rng.randf_range(0.9, 1.3), size.z / 2.0 + 0.03), normal = Vector3.BACK, width = width, tag = tag})
	return out


## All of a building's tags as one cut-out mesh over the graffiti atlas: one draw call.
static func add_graffiti(body: Node3D, spots: Array[Dictionary]) -> void:
	if spots.is_empty():
		return
	if _graffiti_material == null:
		_graffiti_material = TexCache.material(&"graffiti", 0)
		_graffiti_material.vertex_color_use_as_albedo = false
		_graffiti_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		_graffiti_material.alpha_scissor_threshold = 0.5
		_graffiti_material.roughness = 0.7
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cell := Vector2(1.0 / TexGen.GRAFFITI_COLUMNS, 1.0 / TexGen.GRAFFITI_ROWS)
	for spot in spots:
		var normal: Vector3 = spot.normal
		var right: Vector3 = Vector3.UP.cross(normal) * spot.width / 2.0
		var up: Vector3 = Vector3.UP * spot.width / 4.0
		var c: Vector3 = spot.centre
		var uv := Vector2(spot.tag % TexGen.GRAFFITI_COLUMNS, spot.tag / TexGen.GRAFFITI_COLUMNS) * cell
		var corners := [[c - right + up, uv], [c + right + up, uv + Vector2(cell.x, 0)], [c + right - up, uv + cell], [c - right - up, uv + Vector2(0, cell.y)]]
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.set_normal(normal)
			st.set_uv(corners[k][1])
			st.add_vertex(corners[k][0])
	var mesh := st.commit()
	mesh.surface_set_material(0, _graffiti_material)
	var mi := MeshKit.add_mesh(body, "Graffiti", mesh, Vector3.ZERO)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _add_sign(body: Node3D, seed: int, pos: Vector3) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(4.8, 1.5)
	var mat := TexCache.material(&"shop_sign", seed)
	# Crop to the band of the 256 px texture that holds the lettering.
	mat.uv1_scale = Vector3(0.8, 0.25, 1)
	mat.uv1_offset = Vector3(0.1, 0.375, 0)
	mat.vertex_color_use_as_albedo = false
	mat.emission_enabled = true
	mat.emission_texture = mat.albedo_texture
	mat.emission_energy_multiplier = 0.4
	quad.material = mat
	MeshKit.add_mesh(body, "Sign", quad, pos)


static func _add_chimney(body: Node3D, local: Vector2) -> void:
	var cyl := CylinderMesh.new()
	cyl.height = CHIMNEY_HEIGHT
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.6
	cyl.radial_segments = 10
	cyl.material = TexCache.material(&"brick", 7, Vector3(3, 10, 1))
	var mi := MeshKit.add_mesh(body, "Chimney", cyl, Vector3(local.x, CHIMNEY_HEIGHT / 2.0, local.y))
	var shape := CollisionShape3D.new()
	shape.name = "ChimneyShape"
	var c := CylinderShape3D.new()
	c.height = CHIMNEY_HEIGHT
	c.radius = 1.6
	shape.shape = c
	shape.position = mi.position
	body.add_child(shape)
