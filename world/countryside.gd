class_name Countryside
extends RefCounted
## A layout's forests and hedgerows, built per CHUNK-square chunk so they stream and fade in
## pieces. Each chunk is a MultiMesh per kind of tree: textured near, a plain low-poly stand-in
## from NEAR_RANGE to FAR_RANGE, nothing beyond. Every trunk and hedge piece is a simple collider,
## so a car crashes into the wood instead of driving through it.

## 256 m cells divide into 4 x 4 chunks; a chunk fades by its centre, at most 45 m from any tree.
const CHUNK := 64.0
const NEAR_RANGE := 150.0
const FAR_RANGE := 600.0
const KINDS: Array[StringName] = [&"broadleaf", &"spruce", &"poplar", &"hedge"]
## How far a tree or poplar stands off roads, buildings and other hard ground; a hedge piece less.
const TREE_CLEARANCE := 1.5
const HEDGE_CLEARANCE := 0.6
## A hedge is pieces this long laid end to end; poplars stand this far apart along their line.
const HEDGE_PIECE := 1.8
const HEDGE_SIZE := Vector3(1.9, 1.6, 1.1)
const POPLAR_GAP := 7.0
## A forest tree's size against its mesh.
const FOREST_SCALE := Vector2(0.85, 1.2)
## Trees sink this far so their foot never floats where the ground slopes.
const SINK := 0.3
const TRUNK_COLLIDER := Vector2(0.3, 4.0)
const SPRUCE_TINT := Color(0.5, 0.66, 0.46)
const POPLAR_TINT := Color(0.9, 1.0, 0.85)
const HEDGE_TINT := Color(0.72, 0.86, 0.62)
const FAR_COLOURS := {
	&"broadleaf": Color(0.24, 0.36, 0.16),
	&"spruce": Color(0.13, 0.24, 0.13),
	&"poplar": Color(0.27, 0.39, 0.17),
	&"hedge": Color(0.2, 0.32, 0.14),
}

static var _near: Dictionary = {}
static var _far: Dictionary = {}


## The chunks of `cell` that a forest or hedgerow reaches into.
static func chunks_in(layout: EstateLayout, cell: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var per := roundi(WorldCells.SIZE / CHUNK)
	for y in per:
		for x in per:
			var chunk := cell * per + Vector2i(x, y)
			if _touches(layout, chunk_rect(chunk)):
				out.append(chunk)
	return out


static func chunk_rect(chunk: Vector2i) -> Rect2:
	return Rect2(Vector2(chunk) * CHUNK, Vector2(CHUNK, CHUNK))


static func _touches(layout: EstateLayout, r: Rect2) -> bool:
	for f: Dictionary in layout.forests:
		if r.intersects(f.rect):
			return true
	for h: Dictionary in layout.hedges:
		var pts: PackedVector2Array = h.points
		for i in pts.size() - 1:
			if r.intersects(Rect2(pts[i], Vector2.ZERO).expand(pts[i + 1]).grow(1.0)):
				return true
	return false


## Kind -> the world transforms of every tree, poplar and hedge piece anchored in `chunk`.
static func placements(layout: EstateLayout, chunk: Vector2i) -> Dictionary:
	var out := {}
	for kind in KINDS:
		out[kind] = [] as Array[Transform3D]
	var area := chunk_rect(chunk)
	for f: Dictionary in layout.forests:
		if area.intersects(f.rect):
			_forest_into(out, layout, f, area)
	for h: Dictionary in layout.hedges:
		_hedge_into(out, layout, h, area)
	return out


## Trees on a jittered grid laid from the world origin, so neighbouring chunks meet without
## gaps or doubles; each grid point's own seed decides its jitter, kind and size.
static func _forest_into(out: Dictionary, layout: EstateLayout, forest: Dictionary, area: Rect2) -> void:
	var spacing := 10.0 / sqrt(forest.density)
	var mix := RandomNumberGenerator.new()
	mix.seed = forest.seed
	var broadleaf_share := mix.randf_range(0.2, 0.8)
	var r := area.intersection(forest.rect).grow(spacing)
	var rng := RandomNumberGenerator.new()
	for gy in range(floori(r.position.y / spacing), ceili(r.end.y / spacing)):
		for gx in range(floori(r.position.x / spacing), ceili(r.end.x / spacing)):
			rng.seed = hash(Vector3i(forest.seed, gx, gy))
			var at := (Vector2(gx, gy) + Vector2(0.5, 0.5) + Vector2(rng.randf() - 0.5, rng.randf() - 0.5) * 0.8) * spacing
			var kind := &"broadleaf" if rng.randf() < broadleaf_share else &"spruce"
			var size := rng.randf_range(FOREST_SCALE.x, FOREST_SCALE.y)
			var yaw := rng.randf() * TAU
			var stretch := rng.randf_range(0.85, 1.15)
			if not area.has_point(at) or not forest.rect.has_point(at) or not GroundDetail.is_open(layout, at, TREE_CLEARANCE) or _wet(layout, at):
				continue
			out[kind].append(_stand(layout, at, Basis(Vector3.UP, yaw).scaled(Vector3(size, size * stretch, size))))


## Hedge pieces end to end along each segment, poplars spaced out; each segment starts afresh at
## its first point, so a piece's place never depends on which chunk is asking.
static func _hedge_into(out: Dictionary, layout: EstateLayout, hedge: Dictionary, area: Rect2) -> void:
	var poplars: bool = hedge.kind == &"poplars"
	var step := POPLAR_GAP if poplars else HEDGE_PIECE
	var clearance := TREE_CLEARANCE if poplars else HEDGE_CLEARANCE
	var pts: PackedVector2Array = hedge.points
	var rng := RandomNumberGenerator.new()
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		if not area.grow(step).intersects(Rect2(a, Vector2.ZERO).expand(b)):
			continue
		var length := a.distance_to(b)
		var dir := (b - a) / length
		for k in floori(length / step):
			var at := a + dir * (k + 0.5) * step
			if not area.has_point(at) or not GroundDetail.is_open(layout, at, clearance) or _wet(layout, at):
				continue
			rng.seed = hash(at)
			var basis: Basis
			if poplars:
				var size := rng.randf_range(0.85, 1.15)
				basis = Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size, size, size))
			else:
				# Along the line: the mesh's length lies on X.
				basis = Basis(Vector3.UP, -dir.angle()).scaled(Vector3(1.0, rng.randf_range(0.85, 1.15), 1.0))
			out[&"poplar" if poplars else &"hedge"].append(_stand(layout, at, basis))


## In a water's channel, where nothing grows.
static func _wet(layout: EstateLayout, at: Vector2) -> bool:
	return layout.terrain != null and not layout.terrain.water_at(at).is_empty()


static func _stand(layout: EstateLayout, at: Vector2, basis: Basis) -> Transform3D:
	return Transform3D(basis, Vector3(at.x, layout.height_at(at) - SINK, at.y))


## "Countryside_x_y" at the chunk's centre: a near and a far MultiMesh per kind present, and
## "Trunks", one static body holding every trunk's and hedge piece's collider.
static func build(layout: EstateLayout, chunk: Vector2i) -> Node3D:
	var node := Node3D.new()
	node.name = "Countryside_%d_%d" % [chunk.x, chunk.y]
	var centre := chunk_rect(chunk).get_center()
	node.position = Vector3(centre.x, 0, centre.y)
	var body := StaticBody3D.new()
	body.name = "Trunks"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	node.add_child(body)
	var to_local := Transform3D(Basis.IDENTITY, -node.position)
	var all := placements(layout, chunk)
	for kind: StringName in KINDS:
		var transforms: Array[Transform3D] = []
		for t: Transform3D in all[kind]:
			transforms.append(to_local * t)
		if transforms.is_empty():
			continue
		var name := String(kind).capitalize()
		var near := _multimesh(name + "Near", near_mesh(kind), transforms)
		near.visibility_range_end = NEAR_RANGE
		near.visibility_range_end_margin = MeshKit.FADE_MARGIN
		near.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		node.add_child(near)
		var far := _multimesh(name + "Far", far_mesh(kind), transforms)
		far.visibility_range_begin = NEAR_RANGE
		far.visibility_range_end = FAR_RANGE
		far.visibility_range_end_margin = MeshKit.FADE_MARGIN
		far.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(far)
		for t in transforms:
			_add_collider(body, kind, t)
	return node


static func _multimesh(name: String, mesh: Mesh, transforms: Array[Transform3D]) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = name
	mmi.multimesh = mm
	return mmi


## A cylinder up each trunk, or a box round a hedge piece, scaled with the instance.
static func _add_collider(body: StaticBody3D, kind: StringName, t: Transform3D) -> void:
	var shape := CollisionShape3D.new()
	var scale := t.basis.get_scale()
	if kind == &"hedge":
		var box := BoxShape3D.new()
		box.size = HEDGE_SIZE * scale
		shape.shape = box
		shape.transform = Transform3D(t.basis.orthonormalized(), t.origin + Vector3(0, box.size.y / 2.0, 0))
	else:
		var cyl := CylinderShape3D.new()
		cyl.radius = TRUNK_COLLIDER.x * scale.x
		cyl.height = TRUNK_COLLIDER.y * scale.y
		shape.shape = cyl
		shape.position = t.origin + Vector3(0, cyl.height / 2.0, 0)
	body.add_child(shape)


## Builds the shared meshes now (about 20 ms), so the first chunk streamed in later doesn't stall.
static func prepare() -> void:
	for kind in KINDS:
		near_mesh(kind)
		far_mesh(kind)


## The textured mesh of `kind`, built once and shared by every chunk.
static func near_mesh(kind: StringName) -> ArrayMesh:
	if not _near.has(kind):
		match kind:
			&"broadleaf":
				_near[kind] = _broadleaf()
			&"spruce":
				_near[kind] = _spruce()
			&"poplar":
				_near[kind] = _poplar()
			&"hedge":
				_near[kind] = _hedge()
	return _near[kind]


## A forest broadleaf, about 11 m tall: a bare trunk into a round crown. Leaner than a street
## tree (no branches, fewer leaf clusters), as a wood holds hundreds of them.
static func _broadleaf() -> ArrayMesh:
	var wood := _surface()
	PropBuilder.limb(wood, Vector3.ZERO, Vector3(0, 8.0, 0), 0.3, 0.08)
	var leaves := _surface()
	_crown(leaves, Vector3(0, 7.5, 0), Vector3(3.0, 2.6, 3.0), 10, 19, Color.WHITE)
	return _commit(wood, leaves, 0)


## A slim trunk under tiers of drooping leaf cards that narrow to a point: about 14 m tall.
static func _spruce() -> ArrayMesh:
	var wood := _surface()
	PropBuilder.limb(wood, Vector3.ZERO, Vector3(0, 13.0, 0), 0.25, 0.04)
	var leaves := _surface()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var tiers := 4
	for tier in tiers:
		var y := 2.8 + tier * 3.0
		var radius := lerpf(2.6, 0.6, float(tier) / (tiers - 1))
		var count := maxi(3, roundi(radius * 1.5))
		for i in count:
			var out := Vector3.RIGHT.rotated(Vector3.UP, (i + tier * 0.5) * TAU / count)
			var at := Vector3(0, y, 0) + out * radius * 0.55
			PropBuilder.leaf_cards(leaves, at, 0.9 + radius * 0.3, rng.randf() * PI, (out + Vector3(0, 0.6, 0)).normalized(), 2.0, 14.0, SPRUCE_TINT)
	return _commit(wood, leaves, 1)


## A Lombardy poplar: a short trunk under a tall, narrow crown, about 17 m tall.
static func _poplar() -> ArrayMesh:
	var wood := _surface()
	PropBuilder.limb(wood, Vector3.ZERO, Vector3(0, 12.0, 0), 0.28, 0.06)
	var leaves := _surface()
	_crown(leaves, Vector3(0, 10.0, 0), Vector3(1.4, 6.5, 1.4), 12, 13, POPLAR_TINT)
	return _commit(wood, leaves, 2)


## `clusters` of leaf cards spread over an ellipsoid of half-sizes `radii` round `centre` by a
## golden-angle spiral, so the crown looks full from every side.
static func _crown(leaves: SurfaceTool, centre: Vector3, radii: Vector3, clusters: int, seed: int, tint: Color) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var low := centre.y - radii.y
	var high := centre.y + radii.y
	for i in clusters:
		var y := 1.0 - 2.0 * (i + 0.5) / clusters
		var around := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4) * sqrt(1.0 - y * y)
		var dir := around + Vector3(0, y, 0)
		var at := centre + dir * radii * rng.randf_range(0.6, 0.75)
		var half := minf(radii.x, radii.y) * rng.randf_range(0.6, 0.75)
		PropBuilder.leaf_cards(leaves, at, half, rng.randf() * PI, dir.normalized().lerp(Vector3.UP, 0.3).normalized(), low, high, tint)


## A clipped hedge piece along X: a dark core with leaf cards over its sides and top.
static func _hedge() -> ArrayMesh:
	var core := _surface()
	MeshKit.box_into(core, HEDGE_SIZE * Vector3(0.95, 0.9, 0.8), Vector3.ZERO)
	var leaves := _surface()
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	for x: float in [-0.5, 0.5]:
		for y: float in [0.55, 1.2]:
			for z: float in [-0.3, 0.3]:
				var at := Vector3(x, y, z) * Vector3(1, 1, 1) + Vector3(rng.randf_range(-0.1, 0.1), 0, 0)
				PropBuilder.leaf_cards(leaves, at, 0.55, rng.randf() * PI, Vector3(0, 0.5, signf(z)).normalized(), 0.0, HEDGE_SIZE.y, HEDGE_TINT)
	var mesh := ArrayMesh.new()
	core.commit(mesh)
	mesh.surface_set_material(0, MeshKit.flat(FAR_COLOURS[&"hedge"]))
	leaves.commit(mesh)
	mesh.surface_set_material(1, PropBuilder.leaf_material(0))
	return mesh


static func _surface() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _commit(wood: SurfaceTool, leaves: SurfaceTool, leaf_variant: int) -> ArrayMesh:
	wood.generate_normals()
	var mesh := wood.commit()
	mesh.surface_set_material(0, PropBuilder.bark())
	leaves.commit(mesh)
	mesh.surface_set_material(1, PropBuilder.leaf_material(leaf_variant))
	return mesh


## The plain stand-in of `kind` seen from afar: one surface of a few dozen triangles.
static func far_mesh(kind: StringName) -> ArrayMesh:
	if not _far.has(kind):
		var st := _surface()
		var leaf: Color = FAR_COLOURS[kind]
		match kind:
			# Crowns only: past NEAR_RANGE a trunk is a pixel, and the wood reads as its canopy.
			&"broadleaf":
				_lathe(st, [[4.5, 0.0], [6.0, 3.0], [8.5, 3.0], [10.5, 0.0]], leaf)
			&"spruce":
				_lathe(st, [[1.5, 0.0], [2.0, 2.8], [14.0, 0.0]], leaf)
			&"poplar":
				_lathe(st, [[3.0, 0.0], [7.0, 1.4], [12.0, 1.4], [16.5, 0.0]], leaf)
			&"hedge":
				MeshKit.box_into(st, HEDGE_SIZE, Vector3.ZERO)
		st.generate_normals()
		var mesh := st.commit()
		# box_into writes white vertex colours, so the hedge takes its colour from a plain material.
		mesh.surface_set_material(0, MeshKit.flat(leaf) if kind == &"hedge" else _far_material())
		_far[kind] = mesh
	return _far[kind]


static var _far_lathe_material: StandardMaterial3D


static func _far_material() -> StandardMaterial3D:
	if _far_lathe_material == null:
		_far_lathe_material = StandardMaterial3D.new()
		_far_lathe_material.vertex_color_use_as_albedo = true
		_far_lathe_material.vertex_color_is_srgb = true
		_far_lathe_material.roughness = 1.0
	return _far_lathe_material


const LATHE_SIDES := 5


## A surface of revolution about Y through `profile`, a list of [height, radius] from the bottom.
static func _lathe(st: SurfaceTool, profile: Array, colour: Color) -> void:
	st.set_color(colour)
	for p in profile.size() - 1:
		var lo: Array = profile[p]
		var hi: Array = profile[p + 1]
		for i in LATHE_SIDES:
			var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / LATHE_SIDES)
			var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 1) / LATHE_SIDES)
			var quad := [a * lo[1] + Vector3(0, lo[0], 0), b * lo[1] + Vector3(0, lo[0], 0), b * hi[1] + Vector3(0, hi[0], 0), a * hi[1] + Vector3(0, hi[0], 0)]
			# Clockwise seen from outside: Godot's front face. Where the profile closes to a point
			# one triangle of the quad has no area, so it is left out.
			var tris: Array = []
			if hi[1] > 0.0:
				tris.append_array([0, 3, 2])
			if lo[1] > 0.0:
				tris.append_array([0, 2, 1])
			for k: int in tris:
				st.add_vertex(quad[k])
