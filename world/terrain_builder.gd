class_name TerrainBuilder
extends RefCounted
## The ground of one WorldCells cell from a TerrainShape: a mesh at the shape's grid, a coarser one
## for the distance, and a height-map collider. Colour follows slope and height: grass on the
## gentle ground, soil where it steepens, rock on the steepest; a field's crop paints over that.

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
## Each crop's colour. Alpha 0 replaces the grass texture with the colour (keeping the texture's
## grain and adding furrows); alpha 1 tints the grass, for a meadow.
const CROP_COLOURS := {
	&"wheat": Color(0.8, 0.68, 0.36, 0.0),
	&"ploughed": Color(0.4, 0.3, 0.22, 0.0),
	&"rapeseed": Color(0.9, 0.8, 0.16, 0.0),
	&"meadow": Color(0.95, 1.0, 0.72, 1.0),
}
## Metres between a field's furrows, which run along X.
const FURROW := 0.8

static var _material: ShaderMaterial

const _SHADER := "shader_type spatial;
uniform sampler2D grass : source_color, filter_linear_mipmap, repeat_enable;
uniform float grass_brightness = 0.35;
uniform float furrow_per_uv = 5.0;
void fragment() {
	vec3 tex = texture(grass, UV).rgb;
	// Vertex colours are written in sRGB.
	vec3 tint = pow(COLOR.rgb, vec3(2.2));
	float grain = dot(tex, vec3(0.3, 0.59, 0.11)) / grass_brightness;
	float rows = UV.y * furrow_per_uv;
	// Furrows fade out where they shrink below a pixel, before they shimmer.
	float furrow = (0.5 + 0.5 * sin(rows * 6.2832)) * clamp(1.5 - fwidth(rows) * 3.0, 0.0, 1.0);
	vec3 field = tint * mix(1.0, grain, 0.5) * (1.0 - 0.2 * furrow);
	ALBEDO = mix(field, tex * tint, COLOR.a);
	ROUGHNESS = 0.9;
}
"


## Grid rows baked or meshed per Job.step: a few ms each, inside a streamer's frame budget.
const ROWS_PER_STEP := 8
## The distant ground's posts stand this far apart, and it lies this far under the true ground.
const DISTANT_GRID := 32.0
const DISTANT_DROP := 1.0


## A Node3D named "Terrain_x_y" at the cell's origin holding the two meshes and the collider.
## `fields` are the layout's (EstateLayout.fields); those over the cell colour it.
## The whole map's ground, coarse (a post every DISTANT_GRID) and DISTANT_DROP low, one chunk per cell
## named as the cell (WorldBuilder.cell_name): always loaded, so the land runs on past the streamed
## cells to the map's edge. WorldStreamer hides a cell's chunk while the cell's own terrain is in.
static func distant(shape: TerrainShape, size: Vector2) -> Node3D:
	var root := Node3D.new()
	root.name = "DistantGround"
	var n := roundi(WorldCells.SIZE / DISTANT_GRID)
	for cx in ceili(size.x / WorldCells.SIZE):
		for cz in ceili(size.y / WorldCells.SIZE):
			var origin := Vector2(cx, cz) * WorldCells.SIZE
			var tile := PackedFloat32Array()
			for iz in n + 1:
				for ix in n + 1:
					tile.append(shape.rough_height_at(origin + Vector2(ix, iz) * DISTANT_GRID) - DISTANT_DROP)
			var arrays := {}
			_rows_into(arrays, tile, n, 1, 0, n + 1, [], DISTANT_GRID)
			var mi := MeshInstance3D.new()
			mi.name = WorldBuilder.cell_name(Vector2i(cx, cz))
			mi.mesh = _commit(arrays, n + 1)
			mi.position = Vector3(origin.x, 0, origin.y)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mi)
	return root


static func chunk(shape: TerrainShape, cell: Vector2i, fields: Array[Dictionary] = []) -> Node3D:
	var job := Job.new(shape, cell, fields)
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
	## [Rect2 in cell-local metres, colour] of each field over the cell.
	var _crops: Array = []

	func _init(shape: TerrainShape, cell: Vector2i, fields: Array[Dictionary] = []) -> void:
		_shape = shape
		_cell = cell
		var rect := WorldCells.cell_rect(cell)
		for f: Dictionary in fields:
			if rect.grow(TerrainShape.GRID).intersects(f.rect):
				_crops.append([Rect2(f.rect.position - rect.position, f.rect.size), CROP_COLOURS[f.crop]])

	func step() -> bool:
		if not _shape.bake_rows(_cell, ROWS_PER_STEP):
			return false
		var tile := _shape.tile(_cell)
		if _row <= _n:
			var end := mini(_row + ROWS_PER_STEP, _n + 1)
			TerrainBuilder._rows_into(_arrays, tile, _n, 1, _row, end, _crops)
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
		TerrainBuilder._rows_into(coarse, tile, _n, LOD_STEP, 0, _n / LOD_STEP + 1, _crops)
		var far := MeshInstance3D.new()
		far.name = "Far"
		far.mesh = TerrainBuilder._commit(coarse, _n / LOD_STEP + 1)
		far.visibility_range_begin = LOD_RANGE
		far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(far)
		node.add_child(TerrainBuilder._collider(tile, _n))
		return true


static func material() -> ShaderMaterial:
	if _material == null:
		var shader := Shader.new()
		shader.code = _SHADER
		_material = ShaderMaterial.new()
		_material.shader = shader
		var grass := TexCache.texture(&"grass", 0)
		_material.set_shader_parameter(&"grass", grass)
		_material.set_shader_parameter(&"grass_brightness", _brightness(grass.get_image()))
		_material.set_shader_parameter(&"furrow_per_uv", 4.0 / FURROW)
	return _material


## The mean brightness of `img`, in linear light as the shader samples it.
static func _brightness(img: Image) -> float:
	var one := img.duplicate() as Image
	one.convert(Image.FORMAT_RGB8)
	one.resize(1, 1, Image.INTERPOLATE_BILINEAR)
	var c := one.get_pixel(0, 0).srgb_to_linear()
	return c.r * 0.3 + c.g * 0.59 + c.b * 0.11


## Appends grid rows [from, to) of every `step`-th post to `arrays` (vertices, normals, colours, uvs),
## posts inside one of `crops` ([local rect, colour]) taking its colour.
static func _rows_into(arrays: Dictionary, tile: PackedFloat32Array, n: int, step: int, from: int, to: int, crops: Array, grid := TerrainShape.GRID) -> void:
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
			var dx := (tile[pz * row + x1] - tile[pz * row + x0]) / ((x1 - x0) * grid)
			var dz := (tile[z1 * row + px] - tile[z0 * row + px]) / ((z1 - z0) * grid)
			var slope := sqrt(dx * dx + dz * dz)
			var local := Vector2(px, pz) * grid
			verts.append(Vector3(local.x, h, local.y))
			normals.append(Vector3(-dx, 1.0, -dz).normalized())
			var colour := GRASS.lerp(SOIL, smoothstep(SOIL_SLOPE * 0.7, SOIL_SLOPE, slope)).lerp(ROCK, smoothstep(ROCK_SLOPE * 0.8, ROCK_SLOPE, slope))
			for crop: Array in crops:
				if (crop[0] as Rect2).has_point(local):
					colour = crop[1]
			colours.append(colour)
			uvs.append(Vector2(px, pz) * grid / 4.0)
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
