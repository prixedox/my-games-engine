class_name SlabBatch
extends RefCounted
## Ground pieces gathered into one mesh (a surface per material) and one trimesh collider per CHUNK
## square, so a city of thousands of slanted road, pavement and rail slabs costs a few hundred nodes.

const CHUNK := 64.0

## Vector2i chunk -> {surfaces: {Material: SurfaceTool}, faces: Array (of Vector3; an Array, as a packed
## array read from a dictionary is a copy)}
var _chunks: Dictionary = {}


static func chunk_of(xz: Vector2) -> Vector2i:
	return Vector2i(floori(xz.x / CHUNK), floori(xz.y / CHUNK))


func _chunk(key: Vector2i) -> Dictionary:
	if not _chunks.has(key):
		_chunks[key] = {surfaces = {}, faces = []}
	return _chunks[key]


## Two triangles over corners `c` (with `uv`), wound so the face looks along `outward` (Godot's
## front face is clockwise seen from the front), into chunk `key`; into its collider too if `collide`.
func add_quad(key: Vector2i, mat: Material, c: Array[Vector3], uv: Array[Vector2], outward: Vector3, collide: bool) -> void:
	var entry := _chunk(key)
	if not entry.surfaces.has(mat):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		entry.surfaces[mat] = st
	var st: SurfaceTool = entry.surfaces[mat]
	var order: Array[int] = [0, 1, 2, 0, 2, 3]
	if (c[1] - c[0]).cross(c[3] - c[0]).dot(outward) > 0.0:
		order = [0, 2, 1, 0, 3, 2]
	var normal := outward.normalized()
	for i in order:
		st.set_normal(normal)
		st.set_uv(uv[i])
		st.add_vertex(c[i])
		if collide:
			(entry.faces as Array).append(c[i])


## One triangle, wound to face `outward` like add_quad.
func add_triangle(key: Vector2i, mat: Material, c: Array[Vector3], uv: Array[Vector2], outward: Vector3, collide: bool) -> void:
	var entry := _chunk(key)
	if not entry.surfaces.has(mat):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		entry.surfaces[mat] = st
	var st: SurfaceTool = entry.surfaces[mat]
	var order: Array[int] = [0, 1, 2]
	if (c[1] - c[0]).cross(c[2] - c[0]).dot(outward) > 0.0:
		order = [0, 2, 1]
	var normal := outward.normalized()
	for i in order:
		st.set_normal(normal)
		st.set_uv(uv[i])
		st.add_vertex(c[i])
		if collide:
			(entry.faces as Array).append(c[i])


func is_empty() -> bool:
	return _chunks.is_empty()


## One node per chunk under `parent`: a StaticBody3D named "<prefix>_x_z" holding the mesh and, where
## anything collides, its trimesh shape.
func build(parent: Node3D, prefix: String) -> void:
	for key: Vector2i in _chunks:
		var entry: Dictionary = _chunks[key]
		var body := StaticBody3D.new()
		body.name = "%s_%d_%d" % [prefix, key.x, key.y]
		body.collision_layer = Layers.WORLD
		body.collision_mask = 0
		var mesh := ArrayMesh.new()
		for mat: Material in entry.surfaces:
			(entry.surfaces[mat] as SurfaceTool).commit(mesh)
			mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
		var mi := MeshInstance3D.new()
		mi.name = "Mesh"
		mi.mesh = mesh
		body.add_child(mi)
		var faces := PackedVector3Array(entry.faces)
		if not faces.is_empty():
			var shape := ConcavePolygonShape3D.new()
			shape.set_faces(faces)
			var cs := CollisionShape3D.new()
			cs.shape = shape
			body.add_child(cs)
		parent.add_child(body)
