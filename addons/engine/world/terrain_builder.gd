class_name TerrainBuilder
extends RefCounted
## The ground of one WorldCells cell from a TerrainShape: a mesh at the shape's grid, a coarser one
## for the distance, and a height-map collider. Colour follows slope and height: grass on the
## gentle ground, soil where it steepens, rock on the steepest.

## Past this the coarse mesh stands in for the fine one.
const LOD_RANGE := 300.0
## The coarse mesh takes every LOD_STEP-th post (16 m at a 4 m grid).
const LOD_STEP := 4
const GRASS := Color(1, 1, 1)
const SOIL := Color(0.78, 0.66, 0.5)
const ROCK := Color(0.62, 0.6, 0.58)
## Slopes (rise over run) where soil starts showing, and where rock takes over.
const SOIL_SLOPE := 0.35
const ROCK_SLOPE := 0.8

static var _material: StandardMaterial3D


## Grid rows baked or meshed per Job.step: a few ms each, inside a streamer's frame budget.
const ROWS_PER_STEP := 8


## A Node3D named "Terrain_x_y" at the cell's origin holding the two meshes and the collider.
static func chunk(shape: TerrainShape, cell: Vector2i) -> Node3D:
	var job := Job.new(shape, cell)
	while not job.step():
		pass
	return job.node


## Builds one chunk a few rows at a time, for a streamer: call step() until it returns true, then
## take `node`.
class Job:
	var node: Node3D
	var _shape: TerrainShape
	var _cell: Vector2i
	var _n := roundi(WorldCells.SIZE / TerrainShape.GRID)
	var _arrays := {}
	var _row := 0

	func _init(shape: TerrainShape, cell: Vector2i) -> void:
		_shape = shape
		_cell = cell

	func step() -> bool:
		if not _shape.bake_rows(_cell, ROWS_PER_STEP):
			return false
		var tile := _shape.tile(_cell)
		if _row <= _n:
			var end := mini(_row + ROWS_PER_STEP, _n + 1)
			TerrainBuilder._rows_into(_arrays, tile, _n, 1, _row, end)
			_row = end
			return false
		node = Node3D.new()
		node.name = "Terrain_%d_%d" % [_cell.x, _cell.y]
		node.position = Vector3(_cell.x * WorldCells.SIZE, 0, _cell.y * WorldCells.SIZE)
		var near := MeshInstance3D.new()
		near.name = "Near"
		near.mesh = TerrainBuilder._commit(_arrays, _n + 1)
		near.visibility_range_end = LOD_RANGE
		node.add_child(near)
		var coarse := {}
		TerrainBuilder._rows_into(coarse, tile, _n, LOD_STEP, 0, _n / LOD_STEP + 1)
		var far := MeshInstance3D.new()
		far.name = "Far"
		far.mesh = TerrainBuilder._commit(coarse, _n / LOD_STEP + 1)
		far.visibility_range_begin = LOD_RANGE
		far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(far)
		node.add_child(TerrainBuilder._collider(tile, _n))
		return true


static func material() -> StandardMaterial3D:
	if _material == null:
		_material = TexCache.material(&"grass", 0).duplicate()
		_material.vertex_color_use_as_albedo = true
		_material.vertex_color_is_srgb = true
	return _material


## Appends grid rows [from, to) of every `step`-th post to `arrays` (vertices, normals, colours, uvs).
static func _rows_into(arrays: Dictionary, tile: PackedFloat32Array, n: int, step: int, from: int, to: int) -> void:
	if arrays.is_empty():
		arrays.merge({verts = PackedVector3Array(), normals = PackedVector3Array(), colours = PackedColorArray(), uvs = PackedVector2Array()})
	var verts: PackedVector3Array = arrays.verts
	var normals: PackedVector3Array = arrays.normals
	var colours: PackedColorArray = arrays.colours
	var uvs: PackedVector2Array = arrays.uvs
	var row := n + 1
	var count := n / step + 1
	for iz in range(from, to):
		for ix in count:
			var px := ix * step
			var pz := iz * step
			var h := tile[pz * row + px]
			# Slope from the neighbouring posts, clamped at the tile's edges.
			var x0 := maxi(px - step, 0)
			var x1 := mini(px + step, n)
			var z0 := maxi(pz - step, 0)
			var z1 := mini(pz + step, n)
			var dx := (tile[pz * row + x1] - tile[pz * row + x0]) / ((x1 - x0) * TerrainShape.GRID)
			var dz := (tile[z1 * row + px] - tile[z0 * row + px]) / ((z1 - z0) * TerrainShape.GRID)
			var slope := sqrt(dx * dx + dz * dz)
			verts.append(Vector3(px * TerrainShape.GRID, h, pz * TerrainShape.GRID))
			normals.append(Vector3(-dx, 1.0, -dz).normalized())
			colours.append(GRASS.lerp(SOIL, smoothstep(SOIL_SLOPE * 0.7, SOIL_SLOPE, slope)).lerp(ROCK, smoothstep(ROCK_SLOPE * 0.8, ROCK_SLOPE, slope)))
			uvs.append(Vector2(px, pz) * TerrainShape.GRID / 4.0)
	arrays.verts = verts
	arrays.normals = normals
	arrays.colours = colours
	arrays.uvs = uvs


## The mesh of a `count` x `count` grid gathered by _rows_into.
static func _commit(arrays: Dictionary, count: int) -> ArrayMesh:
	var indices := PackedInt32Array()
	indices.resize((count - 1) * (count - 1) * 6)
	var k := 0
	for iz in count - 1:
		for ix in count - 1:
			var a := iz * count + ix
			# Clockwise seen from above: Godot's front face.
			indices[k] = a
			indices[k + 1] = a + 1
			indices[k + 2] = a + count + 1
			indices[k + 3] = a
			indices[k + 4] = a + count + 1
			indices[k + 5] = a + count
			k += 6
	var mesh_arrays := []
	mesh_arrays.resize(Mesh.ARRAY_MAX)
	mesh_arrays[Mesh.ARRAY_VERTEX] = arrays.verts
	mesh_arrays[Mesh.ARRAY_NORMAL] = arrays.normals
	mesh_arrays[Mesh.ARRAY_COLOR] = arrays.colours
	mesh_arrays[Mesh.ARRAY_TEX_UV] = arrays.uvs
	mesh_arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh_arrays)
	mesh.surface_set_material(0, material())
	return mesh


## A height-map collider over the tile. The shape takes one unit per post, so it is scaled up
## uniformly by the grid and its heights scaled down to match.
static func _collider(tile: PackedFloat32Array, n: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Ground"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var hm := HeightMapShape3D.new()
	hm.map_width = n + 1
	hm.map_depth = n + 1
	var data := PackedFloat32Array()
	data.resize(tile.size())
	for i in tile.size():
		data[i] = tile[i] / TerrainShape.GRID
	hm.map_data = data
	var shape := CollisionShape3D.new()
	shape.shape = hm
	shape.scale = Vector3.ONE * TerrainShape.GRID
	shape.position = Vector3(WorldCells.SIZE / 2.0, 0, WorldCells.SIZE / 2.0)
	body.add_child(shape)
	return body
