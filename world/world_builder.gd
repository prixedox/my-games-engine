class_name WorldBuilder
extends RefCounted
## Turns an EstateLayout into the playable district.

const BOUNDARY_HEIGHT := 30.0
const BOUNDARY_THICKNESS := 2.0
## Parked cars start a little above the ground and settle onto their wheels.
const PARKED_DROP := 0.3
## On a layout with terrain the boundary walls reach this much higher, over the hills.
const TERRAIN_HEADROOM := 150.0


## The district as a node tree (Ground, Buildings, Props, Terrain, Detail, Countryside, Cars, Pickups, Pigeons, Boundary),
## or null after a push_error when the layout does not validate.
static func build(layout: EstateLayout) -> Node3D:
	var world := _base(layout)
	if world == null:
		return null
	var buildings := _group(world, "Buildings")
	for i in layout.blocks.size():
		buildings.add_child(block_node(layout, i))
	for i in layout.buildings.size():
		buildings.add_child(building_node(layout, i))
	if not layout.outlines.is_empty():
		buildings.add_child(OutlineBuilder.build_cell(layout, range(layout.outlines.size())))
	var props := _group(world, "Props")
	for i in layout.props.size():
		props.add_child(prop_node(layout, i))
	if layout.terrain != null:
		var terrain := _group(world, "Terrain")
		for cell in WorldCells.cells_within(layout.size / 2.0, layout.size.length(), layout.size):
			terrain.add_child(TerrainBuilder.chunk(layout.terrain, cell, layout.fields))
	var detail := _group(world, "Detail")
	var index := WorldCells.index(layout)
	for cell: Vector2i in index:
		for chunk: Vector2i in index[cell].detail:
			detail.add_child(detail_node(layout, chunk))
	var countryside := _group(world, "Countryside")
	for cell: Vector2i in index:
		for chunk: Vector2i in index[cell].countryside:
			countryside.add_child(Countryside.build(layout, chunk))
	_add_dynamic(world, layout)
	return world


## Everything that stays loaded while cells stream: Ground, Far (block impostors),
## Skyline (far old town and works), Cars, Pickups, Pigeons, Boundary and an empty Cells for a WorldStreamer to fill.
## Null after a push_error when the layout does not validate.
static func build_streamed(layout: EstateLayout) -> Node3D:
	var world := _base(layout)
	if world == null:
		return null
	var far := _group(world, "Far")
	for i in layout.blocks.size():
		var imp := BuildingBuilder.impostor(layout.blocks[i])
		imp.name = "Impostor%d" % i
		far.add_child(imp)
	world.add_child(Skyline.build(layout))
	if layout.terrain != null and layout.distant_ground:
		world.add_child(TerrainBuilder.distant(layout.terrain, layout.size))
	if not layout.outlines.is_empty():
		world.add_child(OutlineBuilder.far(layout))
	for b: Dictionary in layout.buildings:
		# Built now, while the city loads, so streaming them in later never stalls a frame.
		if b.kind == &"town_row":
			TownBuilder.row_mesh(b)
		elif b.kind in IndustryBuilder.KINDS:
			IndustryBuilder.mesh_for(b)
		elif b.kind in ModernBuilder.KINDS:
			ModernBuilder.mesh_for(b)
	if not (layout.forests.is_empty() and layout.hedges.is_empty()):
		Countryside.prepare()
	_add_dynamic(world, layout)
	_group(world, "Cells")
	return world


## The blocks, buildings and props anchored in `cell`, named by their layout index,
## and the cell's ground detail and countryside chunks.
## `index` is WorldCells.index(layout).
static func build_cell(layout: EstateLayout, cell: Vector2i, index: Dictionary) -> Node3D:
	var node := Node3D.new()
	node.name = cell_name(cell)
	if not index.has(cell):
		return node
	for i: int in index[cell].blocks:
		node.add_child(block_node(layout, i))
	for i: int in index[cell].buildings:
		node.add_child(building_node(layout, i))
	for i: int in index[cell].props:
		node.add_child(prop_node(layout, i))
	if not index[cell].outlines.is_empty():
		node.add_child(OutlineBuilder.build_cell(layout, index[cell].outlines))
	for chunk: Vector2i in index[cell].detail:
		node.add_child(detail_node(layout, chunk))
	for chunk: Vector2i in index[cell].countryside:
		node.add_child(Countryside.build(layout, chunk))
	return node


static func cell_name(cell: Vector2i) -> String:
	return "Cell_%d_%d" % [cell.x, cell.y]


static func block_node(layout: EstateLayout, i: int) -> Node3D:
	var block := BuildingBuilder.block(layout.blocks[i])
	block.name = "Block%d" % i
	_lift(layout, block)
	return block


static func building_node(layout: EstateLayout, i: int) -> Node3D:
	var spec: Dictionary = layout.buildings[i].duplicate()
	if spec.kind == &"boiler_house":
		spec.chimney = layout.chimney
	var b := BuildingBuilder.building(spec)
	b.name = "%s%d" % [b.name, i]
	_lift(layout, b)
	return b


static func prop_node(layout: EstateLayout, i: int) -> Node3D:
	var p := PropBuilder.build(layout.props[i])
	p.name = "%s%d" % [p.name, i]
	_lift(layout, p)
	return p


## Stands `node` on the ground under its origin (a no-op on a flat layout).
static func _lift(layout: EstateLayout, node: Node3D) -> void:
	node.position.y += layout.height_at(Vector2(node.position.x, node.position.z))


static func detail_node(layout: EstateLayout, chunk: Vector2i) -> Node3D:
	return GroundDetail.build(layout, chunk)


static func _base(layout: EstateLayout) -> Node3D:
	var err := layout.validate()
	if err != "":
		push_error("WorldBuilder: invalid layout: %s" % err)
		return null
	var world := Node3D.new()
	world.name = "World"
	world.add_child(GroundCache.ground(layout, layout.ground_cache))
	if layout.terrain != null and not layout.terrain.waters.is_empty():
		world.add_child(WaterBuilder.build(layout))
	return world


static func _group(world: Node3D, name: String) -> Node3D:
	var group := Node3D.new()
	group.name = name
	world.add_child(group)
	return group


static func _add_dynamic(world: Node3D, layout: EstateLayout) -> void:
	var cars := _group(world, "Cars")
	for i in layout.parked.size():
		var spot: Dictionary = layout.parked[i]
		var car := CarBuilder.build(spot.kind, spot.seed)
		car.name = "Car%d" % i
		car.position = Vector3(spot.pos.x, layout.height_at(spot.pos) + PARKED_DROP, spot.pos.y)
		car.rotation.y = spot.rot
		cars.add_child(car)
	var pickups := _group(world, "Pickups")
	for spec: Dictionary in layout.pickups:
		var pickup := PickupBuilder.build(spec)
		_lift(layout, pickup)
		pickups.add_child(pickup)
	var pigeons := Pigeons.new()
	pigeons.setup(layout)
	world.add_child(pigeons)
	world.add_child(_boundary(layout.size, BOUNDARY_HEIGHT + (0.0 if layout.terrain == null else TERRAIN_HEADROOM)))


static func _boundary(size: Vector2, h: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Boundary"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var t := BOUNDARY_THICKNESS
	MeshKit.add_box_shape(body, Vector3(t, h, size.y), Vector3(-t / 2.0, -1, size.y / 2.0))
	MeshKit.add_box_shape(body, Vector3(t, h, size.y), Vector3(size.x + t / 2.0, -1, size.y / 2.0))
	MeshKit.add_box_shape(body, Vector3(size.x, h, t), Vector3(size.x / 2.0, -1, -t / 2.0))
	MeshKit.add_box_shape(body, Vector3(size.x, h, t), Vector3(size.x / 2.0, -1, size.y + t / 2.0))
	return body
