class_name WorldCells
extends RefCounted
## The world cut into square cells for streaming, in layout XZ metres.

const SIZE := 256.0


static func cell_of(xz: Vector2) -> Vector2i:
	return Vector2i(floori(xz.x / SIZE), floori(xz.y / SIZE))


static func cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(Vector2(cell) * SIZE, Vector2(SIZE, SIZE))


## 0 inside the cell, else the distance to its nearest edge or corner.
static func distance_to_cell(xz: Vector2, cell: Vector2i) -> float:
	var r := cell_rect(cell)
	return xz.distance_to(xz.clamp(r.position, r.end))


## Cells of a layout of `layout_size` whose rect lies within `radius` of `xz`.
static func cells_within(xz: Vector2, radius: float, layout_size: Vector2) -> Array[Vector2i]:
	var lo := cell_of((xz - Vector2(radius, radius)).max(Vector2.ZERO))
	var hi := cell_of((xz + Vector2(radius, radius)).min(layout_size - Vector2(0.001, 0.001)))
	var out: Array[Vector2i] = []
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			var c := Vector2i(x, y)
			if distance_to_cell(xz, c) <= radius:
				out.append(c)
	return out


## Cell -> {blocks, buildings, props: Array[int]} of layout indices, by anchor:
## a rect's centre for blocks and buildings, `pos` for props; plus `detail`, the
## GroundDetail chunks of every cell the layout covers, and `countryside`, its Countryside chunks
## that hold trees or hedges.
static func index(layout: EstateLayout) -> Dictionary:
	var out := {}
	for y in ceili(layout.size.y / SIZE):
		for x in ceili(layout.size.x / SIZE):
			_entry(out, Vector2i(x, y)).detail = GroundDetail.chunks_in(layout, Vector2i(x, y))
			_entry(out, Vector2i(x, y)).countryside = Countryside.chunks_in(layout, Vector2i(x, y))
	for i in layout.blocks.size():
		_entry(out, cell_of(layout.blocks[i].rect.get_center())).blocks.append(i)
	for i in layout.buildings.size():
		_entry(out, cell_of(layout.buildings[i].rect.get_center())).buildings.append(i)
	for i in layout.props.size():
		_entry(out, cell_of(layout.props[i].pos)).props.append(i)
	for i in layout.outlines.size():
		_entry(out, cell_of(layout.outlines[i].points[0])).outlines.append(i)
	return out


static func _entry(index: Dictionary, cell: Vector2i) -> Dictionary:
	if not index.has(cell):
		index[cell] = {blocks = [] as Array[int], buildings = [] as Array[int], props = [] as Array[int], outlines = [] as Array[int], detail = [] as Array[Vector2i], countryside = [] as Array[Vector2i]}
	return index[cell]
