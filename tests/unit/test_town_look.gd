extends GutTest

const HOUSES: Array[Dictionary] = [
	{bays = 3, floors = 3, paint = 0, style = 0, ground = &"shop", sign = -1},
	{bays = 5, floors = 4, paint = 1, style = 1, ground = &"gate", sign = 2},
	{bays = 4, floors = 3, paint = 2, style = 2, ground = &"door", sign = -1},
]


func _spec(front: Vector2) -> Dictionary:
	var length := TownBuilder.row_length(HOUSES)
	var size := Vector2(length, 12) if absf(front.y) > 0.5 else Vector2(12, length)
	return {kind = &"town_row", rect = Rect2(Vector2(100, 100), size), front = front, seed = 3, houses = HOUSES}


func test_row_is_one_mesh_with_a_collider_per_house() -> void:
	var row := TownBuilder.row(_spec(Vector2(0, 1)))
	autofree(row)
	var meshes := row.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D)
	assert_eq(meshes.size(), 1)
	var shapes := row.get_children().filter(func(n: Node) -> bool: return n is CollisionShape3D)
	assert_eq(shapes.size(), HOUSES.size())
	var mesh: Mesh = meshes[0].mesh
	var mats := {}
	for s in mesh.get_surface_count():
		mats[mesh.surface_get_material(s)] = true
	assert_eq(mats.size(), mesh.get_surface_count(), "one surface per shared material")


func test_row_fills_its_footprint_and_rises_to_the_tallest_house() -> void:
	for front: Vector2 in [Vector2(0, 1), Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0)]:
		var spec := _spec(front)
		var row := TownBuilder.row(spec)
		autofree(row)
		var aabb := (row.get_node("Mesh") as MeshInstance3D).get_aabb()
		var walls := row.transform.basis * Vector3(aabb.size.x, 0, 0)
		var rect: Rect2 = spec.rect
		assert_almost_eq(maxf(absf(walls.x), absf(walls.z)), maxf(rect.size.x, rect.size.y), 0.5, "length along the street, front %s" % front)
		assert_gt(aabb.end.y, TownBuilder.wall_height(HOUSES[1]), "the roof rises over the tallest eaves")


func test_house_front_is_on_the_street_side_of_its_house() -> void:
	var spec := _spec(Vector2(0, 1))
	var rect: Rect2 = spec.rect
	var first := TownBuilder.house_front(spec, 0, 1.5)
	assert_almost_eq(first.z, rect.end.y + 1.5, 0.001, "in front of the street face")
	assert_almost_eq(first.x, rect.position.x + 1.5 * TownBuilder.BAY, 0.001, "mid-way along the first house")
	var west := _spec(Vector2(-1, 0))
	var door := TownBuilder.house_front(west, 1, 1.5)
	assert_almost_eq(door.x, (west.rect as Rect2).position.x - 1.5, 0.001, "a row facing -X has its doors west of it")


func test_town_facades_glow_at_night() -> void:
	NightLights.clear()
	var mat := TownBuilder.facade_material(1)
	assert_true(mat.emission_on_uv2, "the lit-window mask runs on UV2")
	assert_not_null(mat.emission_texture)
	NightLights.apply(1.0)
	assert_gt(mat.emission_energy_multiplier, 0.0)
	NightLights.apply(0.0)


func test_industrial_kinds_build_with_one_collider() -> void:
	for kind: StringName in IndustryBuilder.KINDS:
		var b := BuildingBuilder.building({kind = kind, rect = Rect2(0, 0, 40, 20), height = 12.0, seed = 1, roof = &"saw", sign = 6})
		autofree(b)
		var shapes := b.get_children().filter(func(n: Node) -> bool: return n is CollisionShape3D)
		assert_eq(shapes.size(), 1, "%s collides as one box" % kind)
		assert_true(b.has_node("Mesh"), kind)


func test_steelworks_shift_lights_survive_a_new_game() -> void:
	var spec := {kind = &"shed", rect = Rect2(0, 0, 40, 20), height = 12.0, seed = 1}
	autofree(IndustryBuilder.build(spec))
	NightLights.clear()
	autofree(IndustryBuilder.build(spec))
	NightLights.apply(1.0)
	assert_gt(IndustryBuilder.material(&"shift_glass").emission_energy_multiplier, 0.0, "the night shift is back on after the reset")
	NightLights.apply(0.0)
	assert_eq(IndustryBuilder.material(&"shift_glass").emission_energy_multiplier, 0.0, "and off by day")
	assert_gt(IndustryBuilder.material(&"molten").emission_energy_multiplier, 0.0, "the furnace glows day and night")
