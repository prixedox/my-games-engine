class_name MeshParts
extends RefCounted
## Triangles for one surface, gathered straight into packed arrays. Building a house row
## through SurfaceTool's per-vertex calls cost ~10 ms a row while streaming; appending
## to packed arrays is several times cheaper.

var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var uvs := PackedVector2Array()
var uv2s := PackedVector2Array()
var colours := PackedColorArray()


func add(vertex: Vector3, normal: Vector3, uv: Vector2, colour: Color, uv2 := Vector2.ZERO) -> void:
	vertices.append(vertex)
	normals.append(normal)
	uvs.append(uv)
	uv2s.append(uv2)
	colours.append(colour)


## Appends these triangles to `mesh` as a new surface drawn with `mat`.
## Nothing, when no triangle was added.
func commit_to(mesh: ArrayMesh, mat: Material) -> void:
	if vertices.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_COLOR] = colours
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
