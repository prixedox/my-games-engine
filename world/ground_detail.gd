class_name GroundDetail
extends RefCounted
## Small things on the ground, built per CHUNK-square chunk so they stream and fade in
## pieces: grass tufts along every edge where a lawn meets something hard, and the
## layout's decals (litter, puddles, oil, cracks, patches, worn paths).

const CHUNK := 32.0
## Random points tried per chunk; those on a lawn near an edge grow a tuft.
const TUFT_CANDIDATES := 700
## Tufts grow within this many metres of a lawn's edge, and sparsely anywhere else.
const EDGE_BAND := 1.2
const OPEN_LAWN_SHARE := 0.025
const TUFT_HEIGHT := Vector2(0.3, 0.55)
## Props whose foot grows a ring of tufts, as mowers never reach it.
const RING_KINDS: Array[StringName] = [&"tree", &"lamp"]
const RING_RADIUS := 0.3
## A chunk fades by its centre: these cover the per-tuft shader fade plus half a diagonal.
const TUFT_RANGE := 75.0
const LITTER_RANGE := 60.0
const DECAL_RANGE := 110.0
const LITTER_VARIANTS := 2

## The layout the per-chunk lookup below was built for. Scanning a whole tiled world
## for every chunk cost ~13 ms a chunk, so each chunk's rects, poles and decals are
## sorted out once per layout.
static var _indexed: EstateLayout
static var _by_chunk: Dictionary = {}
static var _tuft_mesh: ArrayMesh
static var _decal_meshes: Dictionary = {}
static var _materials: Dictionary = {}


## The chunks covering `cell` that overlap the layout.
static func chunks_in(layout: EstateLayout, cell: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var r := WorldCells.cell_rect(cell).intersection(Rect2(Vector2.ZERO, layout.size))
	if not r.has_area():
		return out
	var lo := Vector2i((r.position / CHUNK).floor())
	var hi := Vector2i((r.end / CHUNK).ceil())
	for y in range(lo.y, hi.y):
		for x in range(lo.x, hi.x):
			out.append(Vector2i(x, y))
	return out


static func chunk_of(xz: Vector2) -> Vector2i:
	return Vector2i((xz / CHUNK).floor())


## Everything that is not lawn and runs along X or Z or is a box: roads with their pavements,
## paths, parking, rectangular paved areas (shaped ones are in the chunk entries' `polygons`), the tram bed, railways and every building's footprint.
## Slanted roads, paths and rails are in hard_segments instead.
static func hard_rects(layout: EstateLayout) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for road: Dictionary in layout.roads:
		if EstateLayout.is_axis_aligned(road):
			out.append(EstateLayout.segment_rect(road, GroundBuilder.verge_width(road)))
	for path: Dictionary in layout.paths:
		if EstateLayout.is_axis_aligned(path):
			out.append(EstateLayout.segment_rect(path))
	out.append_array(layout.parking)
	for area: Dictionary in layout.areas:
		if not area.has("points"):
			out.append(area.rect)
	for rail: Dictionary in layout.rails:
		if EstateLayout.is_axis_aligned(rail):
			out.append(_rail_rect(rail))
	for f: Dictionary in layout.footprints():
		# Blocks' plinths stand a little proud of the footprint.
		out.append((f.rect as Rect2).grow(0.1))
	if not layout.tram_track.is_empty():
		out.append(_tram_rect(layout))
	return out


## The slanted roads (with their pavements), paths and railways, as segments {from, to, width}.
static func hard_segments(layout: EstateLayout) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for road: Dictionary in layout.roads:
		if not EstateLayout.is_axis_aligned(road):
			out.append({from = road.from, to = road.to, width = road.width + 2.0 * GroundBuilder.verge_width(road)})
	for path: Dictionary in layout.paths:
		if not EstateLayout.is_axis_aligned(path):
			out.append({from = path.from, to = path.to, width = path.width})
	for rail: Dictionary in layout.rails:
		if not EstateLayout.is_axis_aligned(rail):
			out.append({from = rail.from, to = rail.to, width = GroundBuilder.RAIL_BED.x})
	return out


## Height of the walkable surface at `pos`: road, pavement, path, area, tram bed,
## railway or lawn, on the ground's own height.
static func surface_height(layout: EstateLayout, pos: Vector2) -> float:
	return layout.height_at(pos) + _surface_top(layout, pos)


## How far the surface at `pos` stands above the ground.
static func _surface_top(layout: EstateLayout, pos: Vector2) -> float:
	if not layout.tram_track.is_empty() and _tram_rect(layout).has_point(pos):
		return GroundBuilder.TRAM_BED.y
	for r in layout.near(&"rails", pos):
		var rail: Dictionary = layout.rails[r]
		if EstateLayout.on_segment({from = rail.from, to = rail.to, width = GroundBuilder.RAIL_BED.x}, pos):
			return GroundBuilder.RAIL_BED.y
	var near := layout.near(&"roads", pos, GroundBuilder.PAVEMENT_WIDTH)
	for r in near:
		var road: Dictionary = layout.roads[r]
		if EstateLayout.on_segment(road, pos):
			return GroundBuilder.ROAD_TOP
	for lot: Rect2 in layout.parking:
		if lot.has_point(pos):
			return GroundBuilder.ROAD_TOP
	for r in near:
		var road: Dictionary = layout.roads[r]
		if GroundBuilder.verge_width(road) > 0.0 and EstateLayout.on_segment(road, pos, GroundBuilder.verge_width(road)):
			return GroundBuilder.KERB_HEIGHT
	for p in layout.near(&"paths", pos):
		if EstateLayout.on_segment(layout.paths[p], pos):
			return GroundBuilder.PATH_TOP
	for area: Dictionary in layout.areas:
		if EstateLayout.in_area(area, pos):
			return GroundBuilder.AREA_TOP
	return 0.0


static func _rail_rect(rail: Dictionary) -> Rect2:
	return EstateLayout.segment_rect({from = rail.from, to = rail.to, width = GroundBuilder.RAIL_BED.x})


static func _tram_rect(layout: EstateLayout) -> Rect2:
	return EstateLayout.segment_rect({from = layout.tram_track.from, to = layout.tram_track.to, width = GroundBuilder.TRAM_BED.x})


## Where grass tufts stand in `chunk`: on lawns only, dense within EDGE_BAND of
## anything hard or of a tree or lamp foot, sparse elsewhere. Deterministic per chunk.
static func tuft_transforms(layout: EstateLayout, chunk: Vector2i) -> Array[Transform3D]:
	var area := Rect2(Vector2(chunk) * CHUNK, Vector2(CHUNK, CHUNK))
	var entry := _chunk_entry(layout, chunk)
	var rects: Array = entry.rects
	var segments: Array = entry.segments
	var poles: Array[Vector2] = entry.poles
	var lawn := Rect2(Vector2.ZERO, layout.size)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(chunk)
	var out: Array[Transform3D] = []
	for i in TUFT_CANDIDATES:
		var at := area.position + Vector2(rng.randf(), rng.randf()) * CHUNK
		var roll := rng.randf()
		var yaw := rng.randf() * TAU
		var height := rng.randf_range(TUFT_HEIGHT.x, TUFT_HEIGHT.y)
		if not lawn.has_point(at):
			continue
		var edge := _edge_distance(at, rects, poles, segments, entry.polygons)
		if edge < 0.0 or (edge > EDGE_BAND and roll > OPEN_LAWN_SHARE):
			continue
		out.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * height), Vector3(at.x, layout.height_at(at), at.y)))
	return out


## What chunk `chunk` of `layout` needs from the whole layout: the hard rects and
## ring-kind props within reach of its tufts, and the indices of decals anchored in it.
static func _chunk_entry(layout: EstateLayout, chunk: Vector2i) -> Dictionary:
	if _indexed != layout:
		_indexed = layout
		_by_chunk = {}
		var reach := EDGE_BAND + RING_RADIUS
		for r in hard_rects(layout):
			for c in _chunks_touching(r.grow(reach)):
				_by_chunk_entry(c).rects.append(r)
		for area: Dictionary in layout.areas:
			if area.has("points"):
				for c in _chunks_touching((area.rect as Rect2).grow(reach)):
					_by_chunk_entry(c).polygons.append(area)
		for s in hard_segments(layout):
			for c in _chunks_touching(EstateLayout.segment_rect(s, reach)):
				if EstateLayout.segment_hits_rect(s, Rect2(Vector2(c) * CHUNK, Vector2(CHUNK, CHUNK)), reach):
					_by_chunk_entry(c).segments.append(s)
		for p: Dictionary in layout.props:
			if p.kind in RING_KINDS:
				for c in _chunks_touching(Rect2(p.pos, Vector2.ZERO).grow(reach)):
					_by_chunk_entry(c).poles.append(p.pos)
		for i in layout.decals.size():
			_by_chunk_entry(chunk_of(layout.decals[i].pos)).decals.append(i)
	return _by_chunk.get(chunk, {rects = [], segments = [], polygons = [], poles = [] as Array[Vector2], decals = []})


static func _by_chunk_entry(chunk: Vector2i) -> Dictionary:
	if not _by_chunk.has(chunk):
		_by_chunk[chunk] = {rects = [], segments = [], polygons = [], poles = [] as Array[Vector2], decals = []}
	return _by_chunk[chunk]


static func _chunks_touching(r: Rect2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var lo := chunk_of(r.position)
	var hi := chunk_of(r.end)
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			out.append(Vector2i(x, y))
	return out


## True where `at` lies at least `clearance` (at most EDGE_BAND + RING_RADIUS) from everything
## hard and from every tree and lamp foot: open ground a tree or hedge may grow on.
static func is_open(layout: EstateLayout, at: Vector2, clearance: float) -> bool:
	assert(clearance <= EDGE_BAND + RING_RADIUS, "chunks only know the rects within EDGE_BAND + RING_RADIUS")
	var entry := _chunk_entry(layout, chunk_of(at))
	return _edge_distance(at, entry.rects, entry.poles, entry.segments, entry.polygons) >= clearance


## Metres from `at` to the nearest rect, slanted segment, shaped area ({points, rect}) or pole foot;
## negative inside one.
static func _edge_distance(at: Vector2, rects: Array, poles: Array[Vector2], segments: Array = [], polygons: Array = []) -> float:
	var best := INF
	for r: Rect2 in rects:
		if r.has_point(at):
			return -1.0
		best = minf(best, at.distance_to(at.clamp(r.position, r.end)))
	for s: Dictionary in segments:
		var d := EstateLayout.segment_distance(s, at)
		if d < 0.0:
			return -1.0
		best = minf(best, d)
	for a: Dictionary in polygons:
		var box: Rect2 = a.rect
		var gap := at.distance_to(at.clamp(box.position, box.end))
		# Nothing asks how far an edge is past the tufts' reach: walking a far outline is wasted.
		if gap >= best or gap > EDGE_BAND + RING_RADIUS:
			continue
		var pts: PackedVector2Array = a.points
		if gap == 0.0 and Geometry2D.is_point_in_polygon(at, pts):
			return -1.0
		for k in pts.size():
			best = minf(best, at.distance_to(Geometry2D.get_closest_point_to_segment(at, pts[k], pts[(k + 1) % pts.size()])))
	for p in poles:
		best = minf(best, at.distance_to(p) - RING_RADIUS)
	return best


## A decal's instance transform: turned by `rot`, stretched to `size`, lying `lift`
## above the surface at its centre so stacked decals never z-fight.
static func decal_transform(layout: EstateLayout, decal: Dictionary) -> Transform3D:
	var basis := Basis(Vector3.UP, decal.rot) * Basis.from_scale(Vector3(decal.size.x, 1, decal.size.y))
	return Transform3D(basis, Vector3(decal.pos.x, surface_height(layout, decal.pos) + _lift(decal.kind), decal.pos.y))


static func _lift(kind: StringName) -> float:
	match kind:
		&"litter": return 0.025
		&"puddle": return 0.02
		&"oil": return 0.015
		&"dirt": return 0.012
		&"crack": return 0.01
	return 0.006


## The detail of one chunk: its tufts and the decals anchored in it.
static func build(layout: EstateLayout, chunk: Vector2i) -> Node3D:
	var node := Node3D.new()
	node.name = "Detail_%d_%d" % [chunk.x, chunk.y]
	var tufts := tuft_transforms(layout, chunk)
	if not tufts.is_empty():
		var colours: Array[Color] = []
		for t in tufts:
			# Greener in the hollows, straw where the grass dries out.
			colours.append(Color("ffffff").lerp(Color("d8c890"), fposmod(t.origin.x * 0.37 + t.origin.z * 0.61, 1.0) * 0.6))
		_add_multimesh(node, "Tufts", tuft_mesh(), tufts, colours, TUFT_RANGE)
	var groups: Dictionary = {}
	for i: int in _chunk_entry(layout, chunk).decals:
		var d: Dictionary = layout.decals[i]
		if d.kind == &"dirt":
			_add_worn_path(node, layout, d)
			continue
		var key := "%s%d" % [d.kind, d.seed % LITTER_VARIANTS if d.kind == &"litter" else 0]
		if not groups.has(key):
			groups[key] = {kind = d.kind, seed = d.seed, transforms = [] as Array[Transform3D]}
		groups[key].transforms.append(decal_transform(layout, d))
	for key: String in groups:
		var g: Dictionary = groups[key]
		var mesh := _litter_mesh(g.seed % LITTER_VARIANTS) if g.kind == &"litter" else _decal_mesh(g.kind)
		_add_multimesh(node, key.to_pascal_case(), mesh, g.transforms, [], LITTER_RANGE if g.kind == &"litter" else DECAL_RANGE)
	return node


static func _add_multimesh(node: Node3D, name: String, mesh: Mesh, transforms: Array[Transform3D], colours: Array[Color], range_end: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colours.is_empty()
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		if mm.use_colors:
			mm.set_instance_color(i, colours[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = name
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mmi)
	MeshKit.show_within(mmi, range_end)


## Three crossed upright cards one metre tall, darker at the root; instances scale it.
static func tuft_mesh() -> ArrayMesh:
	if _tuft_mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in 3:
			var u := Vector3.RIGHT.rotated(Vector3.UP, k * PI / 3.0) * 0.6
			var corners := [-u + Vector3.UP, u + Vector3.UP, u, -u]
			var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
			for i: int in [0, 1, 2, 0, 2, 3]:
				var shade := 0.6 if i >= 2 else 1.0
				st.set_color(Color(shade, shade, shade))
				st.set_normal(Vector3.UP)
				st.set_uv(uvs[i])
				st.add_vertex(corners[i])
		_tuft_mesh = st.commit()
		_tuft_mesh.surface_set_material(0, Wind.grass_material(TexCache.texture(&"grass_tuft", 0)))
	return _tuft_mesh


## A flat unit square lying on y = 0, facing up, showing `uv` of `mat`'s texture.
static func _flat_quad(uv: Rect2, mat: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_quad_into(st, Vector3.ZERO, Vector2.ONE, 0.0, uv)
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	return mesh


static func _quad_into(st: SurfaceTool, centre: Vector3, size: Vector2, yaw: float, uv: Rect2) -> void:
	var right := Vector3.RIGHT.rotated(Vector3.UP, yaw) * size.x / 2.0
	var back := Vector3.BACK.rotated(Vector3.UP, yaw) * size.y / 2.0
	var corners := [centre - right - back, centre + right - back, centre + right + back, centre - right + back]
	var uvs := [uv.position, Vector2(uv.end.x, uv.position.y), uv.end, Vector2(uv.position.x, uv.end.y)]
	# Clockwise seen from above, so the face points up.
	for i: int in [0, 1, 2, 0, 2, 3]:
		st.set_normal(Vector3.UP)
		st.set_uv(uvs[i])
		st.add_vertex(corners[i])


## The atlas quadrant TexGen's ground_decals paints `kind` into.
static func _decal_mesh(kind: StringName) -> ArrayMesh:
	if not _decal_meshes.has(kind):
		var corner: Vector2 = {&"puddle": Vector2(0, 0), &"oil": Vector2(0.5, 0), &"crack": Vector2(0, 0.5), &"patch": Vector2(0.5, 0.5)}[kind]
		_decal_meshes[kind] = _flat_quad(Rect2(corner, Vector2(0.5, 0.5)), _decal_material(kind))
	return _decal_meshes[kind]


## A handful of litter items scattered over a unit disc, one atlas cell each.
static func _litter_mesh(variant: int) -> ArrayMesh:
	var key := &"litter%d" % variant
	if not _decal_meshes.has(key):
		var rng := RandomNumberGenerator.new()
		rng.seed = variant + 17
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 8:
			var at := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * 0.5
			var cell := rng.randi() % 16
			var uv := Rect2(Vector2(cell % 4, cell / 4) * 0.25, Vector2(0.25, 0.25))
			_quad_into(st, Vector3(at.x, i * 0.002, at.y), Vector2.ONE * rng.randf_range(0.26, 0.4), rng.randf() * TAU, uv)
		var mesh := st.commit()
		mesh.surface_set_material(0, _decal_material(&"litter"))
		_decal_meshes[key] = mesh
	return _decal_meshes[key]


## A worn earth strip across a lawn: the texture tiles along its length.
static func _add_worn_path(node: Node3D, layout: EstateLayout, decal: Dictionary) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_quad_into(st, Vector3.ZERO, decal.size, 0.0, Rect2(0, 0, 1, decal.size.y / decal.size.x))
	var mesh := st.commit()
	mesh.surface_set_material(0, _decal_material(&"dirt"))
	var mi := MeshInstance3D.new()
	mi.name = "WornPath%d" % decal.seed
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.transform = Transform3D(Basis(Vector3.UP, decal.rot), Vector3(decal.pos.x, surface_height(layout, decal.pos) + _lift(&"dirt"), decal.pos.y))
	node.add_child(mi)
	MeshKit.show_within(mi, DECAL_RANGE)


static func _decal_material(kind: StringName) -> StandardMaterial3D:
	if not _materials.has(kind):
		var mat := StandardMaterial3D.new()
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		mat.roughness = 0.95
		match kind:
			&"litter":
				mat.albedo_texture = TexCache.texture(&"litter", 0)
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				mat.alpha_scissor_threshold = 0.5
				mat.roughness = 0.7
			&"dirt":
				mat.albedo_texture = TexCache.texture(&"worn_path", 0)
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_:
				mat.albedo_texture = TexCache.texture(&"ground_decals", 0)
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				if kind == &"puddle":
					# Standing water: dark, mirror-smooth, so it shows the sky.
					mat.roughness = 0.03
					mat.metallic_specular = 1.0
				elif kind == &"oil":
					mat.roughness = 0.35
		_materials[kind] = mat
	return _materials[kind]
