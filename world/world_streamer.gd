class_name WorldStreamer
extends Node
## Builds the world's cells near a target and frees the far ones. Building is
## spread over physics frames under a time budget, so loading never hitches.

signal cell_loaded(cell: Vector2i)
signal cell_unloaded(cell: Vector2i)

const LOAD_RADIUS := 300.0
## Cells between the two radii keep their state, so a target on a border does not thrash.
const UNLOAD_RADIUS := 360.0
const BUILD_BUDGET_USEC := 3000
## Outline buildings go in groups this big, so one item stays near the budget.
const OUTLINES_PER_ITEM := 40

var _layout: EstateLayout
var _index: Dictionary
var _parent: Node3D
## TerrainBuilder.distant's ground beside `_parent`, or null: a cell's chunk hides while its terrain is in.
var _distant: Node3D
## Cells are kept round every one of these (co-op: each player).
var _targets: Array[Node3D] = []
## Cell -> its node under _parent, complete or still filling.
var _cells: Dictionary = {}
## Cell -> [kind: StringName, layout index: int, outline indices: Array[int], or chunk: Vector2i for detail and countryside, or a
## TerrainBuilder.Job for terrain] items still to build.
var _pending: Dictionary = {}


func _ready() -> void:
	assert(BuildingBuilder.DETAIL_RANGE + MeshKit.FADE_MARGIN < LOAD_RADIUS, "a block must never be in detail range while its cell is unloaded")


func setup(layout: EstateLayout, cells_parent: Node3D, target: Node3D) -> void:
	_layout = layout
	_index = WorldCells.index(layout)
	_parent = cells_parent
	_distant = cells_parent.get_parent().get_node_or_null("DistantGround") if cells_parent.get_parent() != null else null
	_targets = [target]


## Streams around `target` alone from now on, e.g. a title screen's flying camera.
func follow(target: Node3D) -> void:
	_targets = [target]


## Also keeps the cells round `target` loaded: a second player in co-op.
func add_target(target: Node3D) -> void:
	if not target in _targets:
		_targets.append(target)


func remove_target(target: Node3D) -> void:
	_targets.erase(target)


func _physics_process(_delta: float) -> void:
	var spots := _spots()
	if spots.is_empty():
		return
	_plan(spots)
	var start := Time.get_ticks_usec()
	# At least one item per frame, so one slow item cannot stall the queue.
	while not _pending.is_empty():
		_build_one(spots)
		if Time.get_ticks_usec() - start >= BUILD_BUDGET_USEC:
			break


## Builds every cell wanted around `xz` (and round the other targets) now, for teleports and boot:
## those within `radius` of a target at once, the rest over the next frames as usual.
func load_now(xz: Vector2, radius := LOAD_RADIUS) -> void:
	var spots := _spots()
	spots.append(xz)
	_plan(spots)
	while not _pending.is_empty() and _nearest(spots, _nearest_pending(spots)) <= radius:
		_build_one(spots)


func _nearest_pending(spots: PackedVector2Array) -> Vector2i:
	var cell: Vector2i = _pending.keys()[0]
	for c: Vector2i in _pending:
		if _nearest(spots, c) < _nearest(spots, cell):
			cell = c
	return cell


## Where the targets stand, freed ones left out.
func _spots() -> PackedVector2Array:
	var out := PackedVector2Array()
	for t in _targets:
		if is_instance_valid(t):
			out.append(Vector2(t.global_position.x, t.global_position.z))
	return out


static func _nearest(spots: PackedVector2Array, cell: Vector2i) -> float:
	var best := INF
	for xz in spots:
		best = minf(best, WorldCells.distance_to_cell(xz, cell))
	return best


func is_loaded(cell: Vector2i) -> bool:
	return _cells.has(cell) and not _pending.has(cell)


func loaded_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for cell: Vector2i in _cells:
		if not _pending.has(cell):
			out.append(cell)
	return out


## Frees every cell and drops the queue; the next frame or load_now starts afresh.
func unload_all() -> void:
	for cell: Vector2i in _cells.keys():
		_unload(cell)


func _plan(spots: PackedVector2Array) -> void:
	for cell: Vector2i in _cells.keys():
		if _nearest(spots, cell) > UNLOAD_RADIUS:
			_unload(cell)
	var wanted: Array[Vector2i] = []
	for xz in spots:
		for cell in WorldCells.cells_within(xz, LOAD_RADIUS, _layout.size):
			if not cell in wanted:
				wanted.append(cell)
	for cell in wanted:
		if _cells.has(cell):
			continue
		var node := Node3D.new()
		node.name = WorldBuilder.cell_name(cell)
		_parent.add_child(node)
		_cells[cell] = node
		var items: Array = []
		if _layout.terrain != null:
			items.append([&"terrain", TerrainBuilder.Job.new(_layout.terrain, cell, _layout.fields)])
		if _index.has(cell):
			for i: int in _index[cell].blocks:
				items.append([&"block", i])
			for i: int in _index[cell].buildings:
				items.append([&"building", i])
			for i: int in _index[cell].props:
				items.append([&"prop", i])
			var outlines: Array[int] = _index[cell].outlines
			for at in range(0, outlines.size(), OUTLINES_PER_ITEM):
				items.append([&"outlines", outlines.slice(at, at + OUTLINES_PER_ITEM)])
			for chunk: Vector2i in _index[cell].detail:
				items.append([&"detail", chunk])
			for chunk: Vector2i in _index[cell].countryside:
				items.append([&"countryside", chunk])
		if items.is_empty():
			cell_loaded.emit(cell)
		else:
			_pending[cell] = items


## Builds the next item of the pending cell nearest to any of `spots`.
func _build_one(spots: PackedVector2Array) -> void:
	var cell := _nearest_pending(spots)
	var item: Array = _pending[cell].pop_front()
	var node: Node3D
	if item[0] == &"terrain":
		var job: TerrainBuilder.Job = item[1]
		if not job.step():
			# Not done: a few rows more next time round.
			_pending[cell].push_front(item)
			return
		node = job.node
		_show_distant(cell, false)
	match item[0]:
		&"block": node = WorldBuilder.block_node(_layout, item[1])
		&"building": node = WorldBuilder.building_node(_layout, item[1])
		&"prop": node = WorldBuilder.prop_node(_layout, item[1])
		&"detail": node = WorldBuilder.detail_node(_layout, item[1])
		&"countryside": node = Countryside.build(_layout, item[1])
		&"outlines": node = OutlineBuilder.build_cell(_layout, item[1])
	_cells[cell].add_child(node)
	if _pending[cell].is_empty():
		_pending.erase(cell)
		cell_loaded.emit(cell)


func _unload(cell: Vector2i) -> void:
	var node: Node3D = _cells[cell]
	# Out of the tree now, so a reload in the same frame can reuse the name.
	_parent.remove_child(node)
	node.queue_free()
	_cells.erase(cell)
	_pending.erase(cell)
	_show_distant(cell, true)
	cell_unloaded.emit(cell)


func _show_distant(cell: Vector2i, on: bool) -> void:
	var chunk := _distant.get_node_or_null(WorldBuilder.cell_name(cell)) as Node3D if _distant != null else null
	if chunk != null:
		chunk.visible = on
