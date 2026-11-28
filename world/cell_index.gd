class_name CellIndex
extends RefCounted
## Ids filed under the WorldCells cell their point lies in, so the ids near a spot are found
## without scanning a whole map's worth of points.

## Vector2i cell -> PackedInt32Array of ids.
var _cells: Dictionary = {}


## Files `id` under the cell of `xz`; an id already filed there is not added twice.
func add(xz: Vector2, id: int) -> void:
	var cell := WorldCells.cell_of(xz)
	var ids: PackedInt32Array = _cells.get(cell, PackedInt32Array())
	if id in ids:
		return
	ids.append(id)
	_cells[cell] = ids


## The ids filed in every cell that reaches within `radius` of `xz`: a superset of those whose
## points are that close, so callers still check the distance. An id filed in several cells
## comes once per cell.
func near(xz: Vector2, radius: float) -> PackedInt32Array:
	var lo := WorldCells.cell_of(xz - Vector2(radius, radius))
	var hi := WorldCells.cell_of(xz + Vector2(radius, radius))
	var out := PackedInt32Array()
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			var cell := Vector2i(x, y)
			if _cells.has(cell) and WorldCells.distance_to_cell(xz, cell) <= radius:
				out.append_array(_cells[cell])
	return out
