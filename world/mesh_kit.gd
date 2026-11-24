class_name MeshKit
extends RefCounted
## Code-built low-poly meshes. UVs are in world metres times `uv_per_metre`,
## so a texture tiles at the same physical size on every mesh.

enum Surface { Z_FACES, X_FACES, Y_FACES }

const AO_BOTTOM := 0.75
## Distance over which detail cross-fades at a visibility range edge.
const FADE_MARGIN := 20.0


## Box resting on y = 0, centred on X and Z. Surfaces follow `Surface` so callers
## can put a facade on the long walls and something else on the gables and roof.
## UV2 tiles at `uv2_per_metre`, for a texture mapped at another scale than the albedo.
static func box(size: Vector3, uv_per_metre: Vector2, ao: bool = true, uv2_per_metre := Vector2.ZERO) -> ArrayMesh:
	var h := size / 2.0
	var mid := Vector3(0, h.y, 0)
	# Each face: centre, viewer's right, viewer's up; right x up = outward normal.
	var groups := [
		[[mid + Vector3(0, 0, h.z), Vector3.RIGHT, Vector3.UP], [mid - Vector3(0, 0, h.z), Vector3.LEFT, Vector3.UP]],
		[[mid + Vector3(h.x, 0, 0), Vector3.FORWARD, Vector3.UP], [mid - Vector3(h.x, 0, 0), Vector3.BACK, Vector3.UP]],
		[[mid + Vector3(0, h.y, 0), Vector3.RIGHT, Vector3.FORWARD], [mid - Vector3(0, h.y, 0), Vector3.LEFT, Vector3.FORWARD]],
	]
	var mesh := ArrayMesh.new()
	for faces: Array in groups:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for f: Array in faces:
			_quad(st, f[0], f[1], f[2], size, uv_per_metre, ao, uv2_per_metre)
		st.commit(mesh)
	return mesh


## Appends a box resting on `pos` to `st`, so hundreds of small boxes (balconies,
## parapets) share one mesh and one draw call.
static func box_into(st: SurfaceTool, size: Vector3, pos: Vector3, uv_per_metre := Vector2(0.25, 0.25)) -> void:
	var h := size / 2.0
	var mid := pos + Vector3(0, h.y, 0)
	for f: Array in [
		[mid + Vector3(0, 0, h.z), Vector3.RIGHT, Vector3.UP], [mid - Vector3(0, 0, h.z), Vector3.LEFT, Vector3.UP],
		[mid + Vector3(h.x, 0, 0), Vector3.FORWARD, Vector3.UP], [mid - Vector3(h.x, 0, 0), Vector3.BACK, Vector3.UP],
		[mid + Vector3(0, h.y, 0), Vector3.RIGHT, Vector3.FORWARD], [mid - Vector3(0, h.y, 0), Vector3.LEFT, Vector3.FORWARD],
	]:
		_quad(st, f[0], f[1], f[2], size, uv_per_metre, false, Vector2.ZERO)


static func _quad(st: SurfaceTool, centre: Vector3, right: Vector3, up: Vector3, size: Vector3, uvpm: Vector2, ao: bool, uv2pm: Vector2) -> void:
	var half_w := absf(right.dot(size)) / 2.0
	var half_h := absf(up.dot(size)) / 2.0
	var normal := right.cross(up)
	var tl := centre - right * half_w + up * half_h
	var tr := centre + right * half_w + up * half_h
	var br := centre + right * half_w - up * half_h
	var bl := centre - right * half_w - up * half_h
	var w := half_w * 2.0 * uvpm.x
	var hgt := half_h * 2.0 * uvpm.y
	# Godot treats clockwise triangles (as the viewer sees them) as front faces.
	for v: Array in [[tl, Vector2(0, 0)], [tr, Vector2(w, 0)], [br, Vector2(w, hgt)], [tl, Vector2(0, 0)], [br, Vector2(w, hgt)], [bl, Vector2(0, hgt)]]:
		var p: Vector3 = v[0]
		var shade := lerpf(AO_BOTTOM, 1.0, p.y / size.y) if ao else 1.0
		st.set_color(Color(shade, shade, shade))
		st.set_normal(normal)
		st.set_uv(v[1])
		if uv2pm != Vector2.ZERO:
			st.set_uv2(v[1] / uvpm * uv2pm)
		st.add_vertex(p)


static var _flat_cache: Dictionary = {}


## A plain-colour material, shared per colour.
static func flat(color: Color) -> StandardMaterial3D:
	if not _flat_cache.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.6
		_flat_cache[color] = mat
	return _flat_cache[color]


## Adds a box MeshInstance3D with one material on every face, as a single
## surface so it costs one draw call.
static func add_box(parent: Node3D, name: String, size: Vector3, pos: Vector3, mat: Material, uv_per_metre := Vector2(0.25, 0.25)) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	box_into(st, size, Vector3.ZERO, uv_per_metre)
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	return add_mesh(parent, name, mesh, pos)


## Replaces every MeshInstance3D child of `parent` with one "Mesh" child holding
## a surface per material, so a prop built from many parts costs a few draw calls.
## Slow on a real GPU: it reads every child mesh back from video memory, stalling the frame.
static func merge_children(parent: Node3D) -> MeshInstance3D:
	var groups: Dictionary = {}
	for mi: MeshInstance3D in parent.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D):
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s)
			if not groups.has(mat):
				groups[mat] = SurfaceTool.new()
				groups[mat].begin(Mesh.PRIMITIVE_TRIANGLES)
			groups[mat].append_from(_plain_surface(mi.mesh, s), 0, mi.transform)
	var mesh := ArrayMesh.new()
	for mat: Material in groups:
		groups[mat].commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	return replace_children(parent, mesh)


## Surface `s` of `mesh` unindexed and with vertex colours (white where it had none), so parts
## built differently join into one surface: append_from drops parts whose arrays differ from the
## first part's, which left the column's base and the catenary pole's arm out of their meshes.
static func _plain_surface(mesh: Mesh, s: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.create_from(mesh, s)
	st.deindex()
	var arrays := st.commit_to_arrays()
	if arrays[Mesh.ARRAY_COLOR] == null:
		var white := PackedColorArray()
		white.resize((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
		white.fill(Color.WHITE)
		arrays[Mesh.ARRAY_COLOR] = white
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


## Replaces every MeshInstance3D child of `parent` with one "Mesh" child showing `mesh`.
static func replace_children(parent: Node3D, mesh: Mesh) -> MeshInstance3D:
	for mi: MeshInstance3D in parent.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D):
		parent.remove_child(mi)
		mi.free()
	return add_mesh(parent, "Mesh", mesh, Vector3.ZERO)


static func add_mesh(parent: Node3D, name: String, mesh: Mesh, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = mesh
	mi.position = pos
	parent.add_child(mi)
	return mi


## Every GeometryInstance3D under `root` (itself included) fades out at `end` metres from the camera.
static func show_within(root: Node, end: float) -> void:
	for g: GeometryInstance3D in _geometry(root):
		g.visibility_range_end = end
		g.visibility_range_end_margin = FADE_MARGIN
		g.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


## `g` fades in at `begin` metres from the camera and stays visible beyond.
static func show_beyond(g: GeometryInstance3D, begin: float) -> void:
	g.visibility_range_begin = begin
	g.visibility_range_begin_margin = FADE_MARGIN
	g.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


static func _geometry(root: Node) -> Array[Node]:
	var out := root.find_children("*", "GeometryInstance3D", true, false)
	if root is GeometryInstance3D:
		out.append(root)
	return out


## Adds a box collider whose bottom sits at `pos`.
static func add_box_shape(body: CollisionObject3D, size: Vector3, pos: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	shape.position = pos + Vector3(0, size.y / 2.0, 0)
	body.add_child(shape)
