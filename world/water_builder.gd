class_name WaterBuilder
extends RefCounted
## A layout's waters (TerrainShape.add_water): the surface, stone embankment walls with a quay
## where a water runs through a pad (a town), bridge decks and railings where roads cross, and an
## Area3D in the water that floods any car driven into it.

## Walls are laid in pieces this long, and stand this far above the land as a parapet.
const WALL_PIECE := 4.0
const WALL_THICKNESS := 0.8
const PARAPET := 0.7
## A paved quay along the top of a wall, over the dip the terrain grid makes at the wall. A
## slanted run crosses the grid's squares corner to corner, so its quay widens to match (see
## quay_width).
const QUAY_WIDTH := TerrainShape.GRID
const QUAY_DEPTH := 0.3
## A bridge deck's concrete under the road, and its railings along the outer edges.
const DECK_DEPTH := 1.0
const RAIL_HEIGHT := 1.1
const RAIL_POST_EVERY := 2.0
const WATER_COLOUR := Color(0.2, 0.3, 0.28)
const RAIL_COLOUR := Color(0.25, 0.28, 0.27)


## "Water" with a child per water, or an empty node for a layout without waters.
static func build(layout: EstateLayout) -> Node3D:
	var root := Node3D.new()
	root.name = "Water"
	if layout.terrain == null:
		return root
	for i in layout.terrain.waters.size():
		root.add_child(_water(layout, layout.terrain.waters[i], i))
	return root


static func _water(layout: EstateLayout, water: Dictionary, index: int) -> Node3D:
	var node := Node3D.new()
	node.name = "Water%d" % index
	var pts: PackedVector2Array = water.points
	var half: float = water.width / 2.0
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var area := WaterArea.new()
	area.name = "Area"
	area.level = water.level
	node.add_child(area)
	for k in pts.size() - 1:
		var a := pts[k]
		var b := pts[k + 1]
		_strip(surface, a, b, half, water.level)
		_area_box(area, a, b, half, water.level)
	# Round the joins, so a bend leaves no notch in the surface.
	for k in range(1, pts.size() - 1):
		_disc(surface, pts[k], half, water.level)
	surface.generate_normals()
	var mesh := surface.commit()
	mesh.surface_set_material(0, _water_material())
	var mi := MeshInstance3D.new()
	mi.name = "Surface"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mi)
	_walls(layout, node, water)
	_bridges(layout, node, water)
	return node


## A flat quad `half` either side of a -> b at `y`, clockwise seen from above.
static func _strip(st: SurfaceTool, a: Vector2, b: Vector2, half: float, y: float) -> void:
	var side := (b - a).normalized().orthogonal() * half
	var c: Array[Vector2] = [a - side, b - side, b + side, a + side]
	if (c[1] - c[0]).cross(c[3] - c[0]) < 0.0:
		c.reverse()
	for i: int in [0, 1, 2, 0, 2, 3]:
		st.add_vertex(Vector3(c[i].x, y, c[i].y))


static func _disc(st: SurfaceTool, at: Vector2, radius: float, y: float) -> void:
	var sides := 12
	for i in sides:
		var p := at + Vector2.RIGHT.rotated(TAU * i / sides) * radius
		var q := at + Vector2.RIGHT.rotated(TAU * (i + 1) / sides) * radius
		# Clockwise seen from above (x right, z down): centre, then the earlier point, then the later.
		st.add_vertex(Vector3(at.x, y, at.y))
		st.add_vertex(Vector3(p.x, y, p.y))
		st.add_vertex(Vector3(q.x, y, q.y))


static func _area_box(area: Area3D, a: Vector2, b: Vector2, half: float, level: float) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var bottom := level - TerrainShape.WATER_DEPTH - 1.0
	var top := level + 0.2
	box.size = Vector3(half * 2.0, top - bottom, a.distance_to(b))
	shape.shape = box
	var mid := (a + b) / 2.0
	shape.transform = Transform3D(Basis(Vector3.UP, atan2(-(b - a).x, -(b - a).y)), Vector3(mid.x, (top + bottom) / 2.0, mid.y))
	area.add_child(shape)


## Stone walls with a quay along both sides of every stretch that runs through a pad, broken where
## a road crosses on a bridge.
## The quay's width beside a wall running along `along` (unit): QUAY_WIDTH on a run along the
## grid, up to QUAY_WIDTH * sqrt(2) on a diagonal, as far as the grid's jagged edge reaches out.
static func quay_width(along: Vector2) -> float:
	return QUAY_WIDTH * (absf(along.x) + absf(along.y))


static func _walls(layout: EstateLayout, node: Node3D, water: Dictionary) -> void:
	var pts: PackedVector2Array = water.points
	var half: float = water.width / 2.0
	var bed: float = water.level - TerrainShape.WATER_DEPTH
	var stone := SurfaceTool.new()
	stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quay := SurfaceTool.new()
	quay.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := StaticBody3D.new()
	body.name = "Walls"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var any := false
	for k in pts.size() - 1:
		var a := pts[k]
		var b := pts[k + 1]
		var along := (b - a).normalized()
		var length := a.distance_to(b)
		var count := maxi(ceili(length / WALL_PIECE), 1)
		var piece := length / count
		var quay_w := quay_width(along)
		for i in count:
			var mid := a + along * piece * (i + 0.5)
			for side: float in [-1.0, 1.0]:
				var out := along.orthogonal() * side
				var land := mid + out * (half + WALL_THICKNESS + 1.0)
				var pad := _pad_under(layout.terrain, land)
				if pad.is_empty() or _crossed(layout, mid + out * (half + WALL_THICKNESS / 2.0)):
					continue
				any = true
				var top: float = pad.height + PARAPET
				var wall_at := mid + out * (half + WALL_THICKNESS / 2.0)
				var size := Vector3(WALL_THICKNESS, top - bed, piece + 0.02)
				var centre := Vector3(wall_at.x, (top + bed) / 2.0, wall_at.y)
				_box_into(stone, centre, along, size)
				_box_shape(body, centre, along, size)
				var quay_at := mid + out * (half + WALL_THICKNESS + quay_w / 2.0)
				var quay_size := Vector3(quay_w, QUAY_DEPTH, piece + 0.02)
				var quay_centre := Vector3(quay_at.x, pad.height + 0.05 - QUAY_DEPTH / 2.0, quay_at.y)
				_box_into(quay, quay_centre, along, quay_size)
				_box_shape(body, quay_centre, along, quay_size)
	if not any:
		return
	node.add_child(body)
	_add_mesh(body, "Stone", stone, TexCache.material(&"town_plinth", 0))
	_add_mesh(body, "Quay", quay, TexCache.material(&"pavement", 0))


## A deck under each road where it crosses the water, and railings along its outer edges.
static func _bridges(layout: EstateLayout, node: Node3D, water: Dictionary) -> void:
	var concrete := SurfaceTool.new()
	concrete.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rails := SurfaceTool.new()
	rails.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := StaticBody3D.new()
	body.name = "Bridges"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var any := false
	for road: Dictionary in layout.roads:
		var span := _span_over(water, road)
		if span.x < 0.0:
			continue
		any = true
		var from: Vector2 = road.from
		var dir: Vector2 = ((road.to as Vector2) - from).normalized()
		var outer: float = road.width / 2.0 + GroundBuilder.verge_width(road)
		var step := TerrainShape.GRID
		var count := maxi(ceili((span.y - span.x) / step), 1)
		for i in count:
			var a := from + dir * lerpf(span.x, span.y, float(i) / count)
			var b := from + dir * lerpf(span.x, span.y, float(i + 1) / count)
			var mid := (a + b) / 2.0
			var y := layout.height_at(mid)
			var run := a.distance_to(b)
			var deck := Vector3(outer * 2.0, DECK_DEPTH, run + 0.05)
			# Just under the road's own surface, so the road is what shows on top.
			var deck_centre := Vector3(mid.x, y + GroundBuilder.ROAD_TOP - 0.02 - DECK_DEPTH / 2.0, mid.y)
			_box_into(concrete, deck_centre, dir, deck)
			_box_shape(body, deck_centre, dir, deck)
			for side: float in [-1.0, 1.0]:
				var edge := mid + dir.orthogonal() * side * (outer - 0.1)
				var rail_y := y + GroundBuilder.KERB_HEIGHT
				_box_into(rails, Vector3(edge.x, rail_y + RAIL_HEIGHT - 0.04, edge.y), dir, Vector3(0.08, 0.08, run + 0.05))
				_box_into(rails, Vector3(edge.x, rail_y + RAIL_HEIGHT * 0.5, edge.y), dir, Vector3(0.04, 0.04, run + 0.05))
				for k in maxi(roundi(run / RAIL_POST_EVERY), 1):
					var post := a.lerp(b, (k + 0.5) / maxi(roundi(run / RAIL_POST_EVERY), 1)) + dir.orthogonal() * side * (outer - 0.1)
					_box_into(rails, Vector3(post.x, rail_y + RAIL_HEIGHT / 2.0, post.y), dir, Vector3(0.06, RAIL_HEIGHT, 0.06))
				_box_shape(body, Vector3(edge.x, rail_y + RAIL_HEIGHT / 2.0, edge.y), dir, Vector3(0.1, RAIL_HEIGHT, run + 0.05))
	if not any:
		return
	node.add_child(body)
	_add_mesh(body, "Deck", concrete, TexCache.material(&"concrete", 0))
	_add_mesh(body, "Railings", rails, MeshKit.flat(RAIL_COLOUR))


## Metres [from, to] along `road` from its `from` end where its centre line lies over `water`'s
## channel (TerrainShape.GRID more each way, onto the banks), or (-1, -1) if it never does.
static func _span_over(water: Dictionary, road: Dictionary) -> Vector2:
	var from: Vector2 = road.from
	var to: Vector2 = road.to
	# A road nowhere near the water's box (grown past `reach`) never crosses it: most of a city's.
	if water.has("box") and not (water.box as Rect2).intersects(Rect2(from, Vector2.ZERO).expand(to), true):
		return Vector2(-1.0, -1.0)
	var length := from.distance_to(to)
	var reach: float = water.width / 2.0 + TerrainShape.GRID
	var first := -1.0
	var last := -1.0
	var t := 0.0
	while t <= length:
		if TerrainShape._distance_to_line(from.lerp(to, t / length), water.points) < reach:
			if first < 0.0:
				first = t
			last = t
		t += 1.0
	if first < 0.0:
		return Vector2(-1.0, -1.0)
	return Vector2(first, minf(last + 1.0, length))


## Whether a road (with its verge) covers `xz`, where a wall gives way to a bridge.
static func _crossed(layout: EstateLayout, xz: Vector2) -> bool:
	for r in layout.near(&"roads", xz, GroundBuilder.PAVEMENT_WIDTH + 1.0):
		var road: Dictionary = layout.roads[r]
		if EstateLayout.on_segment(road, xz, GroundBuilder.verge_width(road) + 1.0):
			return true
	return false


static func _pad_under(terrain: TerrainShape, xz: Vector2) -> Dictionary:
	for pad: Dictionary in terrain.pads:
		if (pad.rect as Rect2).has_point(xz):
			return pad
	return {}


## A box centred on `centre`, its length (size.z) along `along` on the ground, into `st`.
static func _box_into(st: SurfaceTool, centre: Vector3, along: Vector2, size: Vector3) -> void:
	var basis := Basis(Vector3.UP, atan2(-along.x, -along.y))
	var h := size / 2.0
	# Each face: its outward normal and its up; across = up x normal, so the corners below run
	# clockwise seen from outside, Godot's front face.
	for f: Array in [[Vector3.RIGHT, Vector3.UP], [Vector3.LEFT, Vector3.UP], [Vector3.BACK, Vector3.UP],
			[Vector3.FORWARD, Vector3.UP], [Vector3.UP, Vector3.BACK], [Vector3.DOWN, Vector3.FORWARD]]:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v := u.cross(n)
		var corners: Array[Vector3] = []
		for c: Vector2 in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1)]:
			corners.append((n + u * c.y + v * c.x) * h)
		var normal := basis * n
		for i: int in [0, 1, 2, 0, 2, 3]:
			var local := corners[i]
			st.set_normal(normal)
			# Metres across the face, at the stone and concrete textures' scale.
			st.set_uv(Vector2(local.dot(v), local.dot(u)) * 0.5)
			st.add_vertex(centre + basis * local)


static func _box_shape(body: StaticBody3D, centre: Vector3, along: Vector2, size: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.transform = Transform3D(Basis(Vector3.UP, atan2(-along.x, -along.y)), centre)
	body.add_child(shape)


static func _add_mesh(parent: Node3D, name: String, st: SurfaceTool, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = st.commit()
	mi.mesh.surface_set_material(0, mat)
	parent.add_child(mi)


static var _water_mat: StandardMaterial3D


static func _water_material() -> StandardMaterial3D:
	if _water_mat == null:
		_water_mat = StandardMaterial3D.new()
		_water_mat.albedo_color = WATER_COLOUR
		_water_mat.roughness = 0.08
		_water_mat.metallic = 0.1
	return _water_mat
