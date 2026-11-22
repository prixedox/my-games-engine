class_name FacadeLife
extends RefCounted
## What the tenants added to a panel block: TV aerials and a few satellite dishes on
## the roof, washing on lines and geraniums in boxes on some balconies. Each thing is
## one shared mesh drawn as a MultiMesh per block, under a "Life" node that the
## block fades out at RANGE.

## Small enough to vanish well before the block swaps to its impostor.
const RANGE := 160.0
const AERIAL_SPACING := 7.0
## Every aerial points at the same far transmitter, give or take.
const AERIAL_YAW := 0.6
const ROOF_DISHES := 2
const LAUNDRY_SHARE := 0.14
const FLOWER_SHARE := 0.22
const BALCONY_DISH_SHARE := 0.03
## Height of the washing line above a balcony's slab.
const LINE_HEIGHT := 1.85
const CLOTHES: Array[Color] = [
	Color("eeeae0"), Color("dcd8cc"), Color("4a6ea8"), Color("a8322a"), Color("e0c050"),
	Color("6b8a5a"), Color("c8a0b0"), Color("3a3a44"),
]
const FLOWERS: Array[Color] = [Color("c8302a"), Color("e05a7a"), Color("f0ece0")]
const METAL := Color("8a8e90")
const DISH_WHITE := Color("e2e0d8")

static var _meshes: Dictionary = {}
static var _painted: StandardMaterial3D


## Adds the "Life" node to a block of `size` whose balconies stand at `balconies`.
static func add_to_block(body: Node3D, size: Vector3, along_x: bool, seed: int, balconies: Array[Transform3D]) -> void:
	var life := Node3D.new()
	life.name = "Life"
	body.add_child(life)
	_add(life, "Aerials", _aerial_mesh(), aerial_transforms(size, along_x, seed))
	var dishes := roof_dish_transforms(size, along_x, seed)
	dishes.append_array(pick(balconies, BALCONY_DISH_SHARE, seed, 3).map(_on_railing))
	_add(life, "Dishes", _dish_mesh(), dishes)
	var laundry := pick(balconies, LAUNDRY_SHARE, seed, 1)
	for variant in 2:
		_add(life, "Laundry%d" % variant, _laundry_mesh(variant), laundry.filter(func(t: Transform3D) -> bool: return _variant(t) == variant))
	_add(life, "Flowers", _flower_mesh(), pick(balconies, FLOWER_SHARE, seed, 2))


## The share of `from` a block picks, stable per (block seed, salt) and spread
## evenly instead of clumping, so neighbouring blocks differ.
static func pick(from: Array[Transform3D], share: float, seed: int, salt: int) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i in from.size():
		if posmod(hash([seed, salt, i]), 1000) < share * 1000.0:
			out.append(from[i])
	return out


## Aerials along the roof's long axis, clear of the lift motor room.
static func aerial_transforms(size: Vector3, along_x: bool, seed: int) -> Array[Transform3D]:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed, &"aerials"])
	var length := size.x if along_x else size.z
	var depth := size.z if along_x else size.x
	var motor := -length / 4.0
	var out: Array[Transform3D] = []
	var along := -length / 2.0 + 2.0
	while along < length / 2.0 - 2.0:
		var at := along + rng.randf_range(-1.5, 1.5)
		var across := rng.randf_range(-depth / 2.0 + 1.5, depth / 2.0 - 1.5)
		var yaw := AERIAL_YAW + rng.randf_range(-0.15, 0.15)
		var scale := rng.randf_range(0.8, 1.2)
		along += AERIAL_SPACING
		if absf(at - motor) < 3.5:
			continue
		var pos := Vector3(at, size.y, across) if along_x else Vector3(across, size.y, at)
		out.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale), pos))
	return out


static func roof_dish_transforms(size: Vector3, along_x: bool, seed: int) -> Array[Transform3D]:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed, &"dishes"])
	var length := size.x if along_x else size.z
	var depth := size.z if along_x else size.x
	var out: Array[Transform3D] = []
	for i in ROOF_DISHES:
		var at := rng.randf_range(0.05, 0.45) * length * (1.0 if i % 2 == 0 else -1.0)
		var across := (depth / 2.0 - 0.8) * (1.0 if rng.randf() < 0.5 else -1.0)
		var pos := Vector3(at, size.y, across) if along_x else Vector3(across, size.y, at)
		# Dishes look south-west, towards the satellites.
		out.append(Transform3D(Basis(Vector3.UP, -2.4 + rng.randf_range(-0.2, 0.2)), pos))
	return out


## A balcony's transform moved onto the end of its railing, for a dish clamped there.
static func _on_railing(balcony: Transform3D) -> Transform3D:
	return balcony * Transform3D(Basis.IDENTITY, Vector3(BuildingBuilder.BAY_WIDTH / 2.0 - 0.5, 0.55, BuildingBuilder.BALCONY_DEPTH))


static func _variant(t: Transform3D) -> int:
	return posmod(hash(t.origin), 2)


static func _add(life: Node3D, name: String, mesh: Mesh, transforms: Array) -> void:
	if transforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = name
	mmi.multimesh = mm
	life.add_child(mmi)


## One material for everything here: colour rides on the vertices.
static func _painted_material() -> StandardMaterial3D:
	if _painted == null:
		_painted = StandardMaterial3D.new()
		_painted.vertex_color_use_as_albedo = true
		_painted.vertex_color_is_srgb = true
		_painted.roughness = 0.8
	return _painted


## A box resting on `pos`, every face `color`.
static func _box(st: SurfaceTool, size: Vector3, pos: Vector3, color: Color) -> void:
	var h := size / 2.0
	var mid := pos + Vector3(0, h.y, 0)
	for f: Array in [
		[Vector3.BACK, Vector3.RIGHT, Vector3.UP, h.x, h.y, h.z], [Vector3.FORWARD, Vector3.LEFT, Vector3.UP, h.x, h.y, h.z],
		[Vector3.RIGHT, Vector3.FORWARD, Vector3.UP, h.z, h.y, h.x], [Vector3.LEFT, Vector3.BACK, Vector3.UP, h.z, h.y, h.x],
		[Vector3.UP, Vector3.RIGHT, Vector3.FORWARD, h.x, h.z, h.y], [Vector3.DOWN, Vector3.LEFT, Vector3.FORWARD, h.x, h.z, h.y],
	]:
		var normal: Vector3 = f[0]
		var right: Vector3 = f[1] * f[3]
		var up: Vector3 = f[2] * f[4]
		var centre: Vector3 = mid + normal * f[5]
		var corners := [centre - right + up, centre + right + up, centre + right - up, centre - right - up]
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.set_color(color)
			st.set_normal(normal)
			# Every vertex carries a UV so boxes mix with UV-mapped cloth in one surface.
			st.set_uv(Vector2.ZERO)
			st.add_vertex(corners[k])


static func _commit(key: StringName, st: SurfaceTool, mat: Material) -> ArrayMesh:
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	_meshes[key] = mesh
	return mesh


## A mast with two yagi booms of crossed elements, pointing along +Z.
static func _aerial_mesh() -> ArrayMesh:
	if _meshes.has(&"aerial"):
		return _meshes[&"aerial"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, Vector3(0.05, 3.0, 0.05), Vector3.ZERO, METAL)
	for boom: Array in [[2.85, 1.8, 0.9], [2.2, 1.1, 0.6]]:
		var y: float = boom[0]
		var length: float = boom[1]
		_box(st, Vector3(0.035, 0.035, length), Vector3(0, y, 0.2), METAL)
		var count := 6
		for i in count:
			var z := 0.2 - length / 2.0 + length * (i + 0.5) / count
			_box(st, Vector3(lerpf(boom[2], boom[2] * 0.5, float(i) / count), 0.02, 0.02), Vector3(0, y + 0.01, z), METAL)
	return _commit(&"aerial", st, _painted_material())


## A shallow bowl on a short post, facing +Z and tilted up at the sky, with its feed arm.
static func _dish_mesh() -> ArrayMesh:
	if _meshes.has(&"dish"):
		return _meshes[&"dish"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, Vector3(0.05, 0.6, 0.05), Vector3.ZERO, METAL)
	var centre := Vector3(0, 0.75, 0.05)
	var tilt := Basis(Vector3.RIGHT, -0.45)
	var sides := 12
	var radius := 0.4
	for i in sides:
		var a := Vector3.RIGHT.rotated(Vector3.BACK, TAU * i / sides) * radius
		var b := Vector3.RIGHT.rotated(Vector3.BACK, TAU * (i + 1) / sides) * radius
		var hollow := Vector3(0, 0, -0.12)
		# Front of the bowl, then its back, so it shows from every side.
		for tri: Array in [[hollow, a, b], [hollow, b, a]]:
			var n := ((tri[1] - tri[0]) as Vector3).cross(tri[2] - tri[0]).normalized()
			for p: Vector3 in tri:
				st.set_color(DISH_WHITE)
				st.set_normal(tilt * n)
				st.set_uv(Vector2.ZERO)
				st.add_vertex(centre + tilt * p)
	_box(st, Vector3(0.025, 0.025, 0.45), centre + tilt * Vector3(0, -0.3, 0.12), METAL)
	return _commit(&"dish", st, _painted_material())


## A line across the balcony with a few garments hung on it. UV.y runs 0 at the line
## to 1 at each hem, for the cloth shader's swing.
static func _laundry_mesh(variant: int) -> ArrayMesh:
	var key := StringName("laundry%d" % variant)
	if _meshes.has(key):
		return _meshes[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = variant + 41
	var z := BuildingBuilder.BALCONY_DEPTH - 0.3
	var half := BuildingBuilder.BAY_WIDTH / 2.0 - 0.25
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, Vector3(half * 2.0, 0.015, 0.015), Vector3(0, LINE_HEIGHT, z), Color("d8d8d0"))
	var x := -half + 0.1
	while x < half - 0.3:
		var width := rng.randf_range(0.3, 0.75)
		var drop := rng.randf_range(0.4, 0.8)
		var color := CLOTHES[rng.randi() % CLOTHES.size()]
		var right := minf(x + width, half - 0.05)
		var corners := [Vector3(x, LINE_HEIGHT, z), Vector3(right, LINE_HEIGHT, z), Vector3(right, LINE_HEIGHT - drop, z), Vector3(x, LINE_HEIGHT - drop, z)]
		var vs := [0.0, 0.0, 1.0, 1.0]
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.set_color(color)
			st.set_normal(Vector3.BACK)
			st.set_uv(Vector2(0, vs[k]))
			st.add_vertex(corners[k])
		x = right + rng.randf_range(0.05, 0.2)
	# The line's UV.y is 0, so it holds still while the garments swing.
	return _commit(key, st, Wind.cloth_material())


## A planter hung outside the balcony front, full of geraniums.
static func _flower_mesh() -> ArrayMesh:
	if _meshes.has(&"flowers"):
		return _meshes[&"flowers"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var front := BuildingBuilder.BALCONY_DEPTH + 0.12
	var top := 1.05
	_box(st, Vector3(1.2, 0.2, 0.2), Vector3(0, top - 0.2, front), Color("9a5a3a"))
	_box(st, Vector3(1.15, 0.12, 0.22), Vector3(0, top, front), Color("3f5f2a"))
	var colour := FLOWERS[rng.randi() % FLOWERS.size()]
	for i in 9:
		var at := Vector3(rng.randf_range(-0.52, 0.52), top + 0.08, front + rng.randf_range(-0.07, 0.07))
		_box(st, Vector3.ONE * rng.randf_range(0.1, 0.15), at, colour if rng.randf() < 0.8 else FLOWERS[rng.randi() % FLOWERS.size()])
	return _commit(&"flowers", st, _painted_material())
