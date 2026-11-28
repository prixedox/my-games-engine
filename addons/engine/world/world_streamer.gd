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

var _layout: EstateLayout
var _index: Dictionary
var _parent: Node3D
var _target: Node3D
## Cell -> its node under _parent, complete or still filling.
var _cells: Dictionary = {}
## Cell -> [kind: StringName, layout index: int, or chunk: Vector2i for detail, or a
## TerrainBuilder.Job for terrain] items still to build.
var _pending: Dictionary = {}


func _ready() -> void:
	assert(BuildingBuilder.DETAIL_RANGE + MeshKit.FADE_MARGIN < LOAD_RADIUS, "a block must never be in detail range while its cell is unloaded")


func setup(layout: EstateLayout, cells_parent: Node3D, target: Node3D) -> void:
	_layout = layout
	_index = WorldCells.index(layout)
	_parent = cells_parent
	_target = target


## Streams around `target` from now on, e.g. a title screen's flying camera.
func follow(target: Node3D) -> void:
	_target = target


func _physics_process(_delta: float) -> void:
	if _target == null:
		return
	var xz := Vector2(_target.global_position.x, _target.global_position.z)
	_plan(xz)
	var start := Time.get_ticks_usec()
	# At least one item per frame, so one slow item cannot stall the queue.
	while not _pending.is_empty():
		_build_one(xz)
		if Time.get_ticks_usec() - start >= BUILD_BUDGET_USEC:
			break


## Builds every cell wanted around `xz` now. For teleports and boot.
func load_now(xz: Vector2) -> void:
	_plan(xz)
	while not _pending.is_empty():
		_build_one(xz)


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


func _plan(xz: Vector2) -> void:
	for cell: Vector2i in _cells.keys():
		if WorldCells.distance_to_cell(xz, cell) > UNLOAD_RADIUS:
			_unload(cell)
	for cell in WorldCells.cells_within(xz, LOAD_RADIUS, _layout.size):
		if _cells.has(cell):
			continue
		var node := Node3D.new()
		node.name = WorldBuilder.cell_name(cell)
		_parent.add_child(node)
		_cells[cell] = node
		var items: Array = []
		if _layout.terrain != null:
			items.append([&"terrain", TerrainBuilder.Job.new(_layout.terrain, cell)])
		if _index.has(cell):
			for i: int in _index[cell].blocks:
				items.append([&"block", i])
			for i: int in _index[cell].buildings:
				items.append([&"building", i])
			for i: int in _index[cell].props:
				items.append([&"prop", i])
			for chunk: Vector2i in _index[cell].detail:
				items.append([&"detail", chunk])
		if items.is_empty():
			cell_loaded.emit(cell)
		else:
			_pending[cell] = items


## Builds the next item of the pending cell nearest to `xz`.
func _build_one(xz: Vector2) -> void:
	var cell: Vector2i = _pending.keys()[0]
	for c: Vector2i in _pending:
		if WorldCells.distance_to_cell(xz, c) < WorldCells.distance_to_cell(xz, cell):
			cell = c
	var item: Array = _pending[cell].pop_front()
	var node: Node3D
	if item[0] == &"terrain":
		var job: TerrainBuilder.Job = item[1]
		if not job.step():
			# Not done: a few rows more next time round.
			_pending[cell].push_front(item)
			return
		node = job.node
	match item[0]:
		&"block": node = WorldBuilder.block_node(_layout, item[1])
		&"building": node = WorldBuilder.building_node(_layout, item[1])
		&"prop": node = WorldBuilder.prop_node(_layout, item[1])
		&"detail": node = WorldBuilder.detail_node(_layout, item[1])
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
	cell_unloaded.emit(cell)
