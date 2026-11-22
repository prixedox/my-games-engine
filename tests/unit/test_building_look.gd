extends GutTest

const BLOCK := {rect = Rect2(40, 60, 120, 14), floors = 12, entrances = 4, seed = 1}
const TOWER := {rect = Rect2(180, 260, 24, 24), floors = 13, entrances = 1, seed = 5}


func _block(spec: Dictionary) -> StaticBody3D:
	var block := BuildingBuilder.block(spec)
	autofree(block)
	return block


func _size(spec: Dictionary) -> Vector3:
	return Vector3(spec.rect.size.x, spec.floors * BuildingBuilder.FLOOR_HEIGHT, spec.rect.size.y)


func test_balconies_hang_off_both_facades_above_the_ground_floor() -> void:
	for spec: Dictionary in [BLOCK, TOWER]:
		var size := _size(spec)
		var faces := {}
		for t in BuildingBuilder.balcony_transforms(size, true, spec.seed):
			assert_between(t.origin.y, BuildingBuilder.FLOOR_HEIGHT - 0.01, size.y - BuildingBuilder.FLOOR_HEIGHT + 0.01, "between the first and top floor")
			faces[signf(t.origin.z)] = true
		assert_eq(faces.size(), 2, "both facades carry balconies")


func test_balconies_are_one_multimesh() -> void:
	var balconies: MultiMeshInstance3D = _block(BLOCK).get_node("Balconies")
	assert_eq(balconies.multimesh.instance_count, BuildingBuilder.balcony_transforms(_size(BLOCK), true, BLOCK.seed).size())
	assert_eq(balconies.multimesh.mesh.get_surface_count(), 2, "slab and painted front")


func test_balcony_columns_line_up_with_the_window_bays() -> void:
	var all := BuildingBuilder.balcony_transforms(_size(BLOCK), true, BLOCK.seed)
	assert_gt(all.size(), 100)
	for t in all:
		# Bays start at each facade's left edge as seen from outside, as the texture does.
		var from_left := 60.0 + t.origin.x if t.origin.z > 0.0 else 60.0 - t.origin.x
		assert_almost_eq(fposmod(from_left, BuildingBuilder.BAY_WIDTH), BuildingBuilder.BAY_WIDTH / 2.0, 0.01, "centred on its window")
		assert_almost_eq(absf(t.origin.z), 7.0, 0.01, "hangs on a facade")
		assert_almost_eq(t.basis.z.dot(Vector3(0, 0, signf(t.origin.z))), 1.0, 0.001, "faces out")


func test_balconies_on_a_block_along_z_face_out_too() -> void:
	for t in BuildingBuilder.balcony_transforms(Vector3(14, 8 * BuildingBuilder.FLOOR_HEIGHT, 90), false, 3):
		assert_almost_eq(absf(t.origin.x), 7.0, 0.01)
		assert_almost_eq(t.basis.z.dot(Vector3(signf(t.origin.x), 0, 0)), 1.0, 0.001, "faces out")


func test_roof_has_a_parapet_not_a_lid() -> void:
	var block := _block(BLOCK)
	var roof := (block.get_node("Roof") as MeshInstance3D).get_aabb()
	var height: float = BLOCK.floors * BuildingBuilder.FLOOR_HEIGHT
	assert_almost_eq(roof.position.y, height, 0.01)
	assert_gt(roof.size.y, 0.6, "parapet stands up round the roof")
	assert_lt((block.get_node("Roof") as MeshInstance3D).mesh.get_faces().size() / 3, 60, "a ring of four walls")


func test_shops_get_an_awning_and_a_cornice() -> void:
	var shop := BuildingBuilder.building({kind = &"shop", rect = Rect2(100, 100, 20, 12), height = 4.0, seed = 0})
	autofree(shop)
	assert_true(shop.has_node("Awning"))
	assert_true(shop.has_node("Cornice"))
	var awning := (shop.get_node("Awning") as MeshInstance3D)
	assert_gt(awning.position.z + awning.get_aabb().end.z, 6.5, "awning sticks out past the shop front")


func test_garage_doors_are_split_by_pillars() -> void:
	var row := BuildingBuilder.building({kind = &"garage_row", rect = Rect2(60, 30, 72, 7), height = 2.6, seed = 1})
	autofree(row)
	var pillars := (row.get_node("Pillars") as MeshInstance3D).mesh.get_faces().size() / 36
	assert_eq(pillars, 72 / int(BuildingBuilder.GARAGE_WIDTH) + 1, "one post per door seam")


func test_blocks_share_a_few_texture_variants() -> void:
	var a := BuildingBuilder.facade_material(3)
	assert_eq(BuildingBuilder.facade_material(3 + BuildingBuilder.TEXTURE_VARIANTS * 125), a, "a far block reuses a facade instead of painting a new one")
	assert_eq(BuildingBuilder.gable_material(4 + BuildingBuilder.TEXTURE_VARIANTS), BuildingBuilder.gable_material(4))


func test_small_buildings_reuse_textures_across_districts() -> void:
	var before := TexCache.generated_count()
	for district in 3:
		for kind: StringName in [&"shop", &"garage_row", &"boiler_house"]:
			autofree(BuildingBuilder.building({kind = kind, rect = Rect2(100, 100, 20, 12), height = 4.0, seed = 2 + district * BuildingBuilder.TEXTURE_VARIANTS * 1000, chimney = Vector2(110, 106)}))
		if district == 0:
			before = TexCache.generated_count()
	assert_eq(TexCache.generated_count(), before, "later districts paint nothing new")


func test_aerials_stand_on_the_roof_clear_of_the_lift_room() -> void:
	var size := _size(BLOCK)
	var aerials := FacadeLife.aerial_transforms(size, true, BLOCK.seed)
	assert_gt(aerials.size(), 10, "an aerial for most flats' stairwells")
	for t in aerials:
		assert_almost_eq(t.origin.y, size.y, 0.001, "on the roof slab")
		assert_lt(absf(t.origin.x), size.x / 2.0 - 1.0, "inside the parapet")
		assert_lt(absf(t.origin.z), size.z / 2.0 - 1.0, "inside the parapet")
		assert_gt(absf(t.origin.x + size.x / 4.0), 3.0, "clear of the lift motor room")
	assert_eq(aerials, FacadeLife.aerial_transforms(size, true, BLOCK.seed), "same block, same aerials")


func test_tenants_dress_a_share_of_the_balconies() -> void:
	var balconies := BuildingBuilder.balcony_transforms(_size(BLOCK), true, BLOCK.seed)
	var laundry := FacadeLife.pick(balconies, FacadeLife.LAUNDRY_SHARE, BLOCK.seed, 1)
	assert_between(float(laundry.size()) / balconies.size(), FacadeLife.LAUNDRY_SHARE * 0.5, FacadeLife.LAUNDRY_SHARE * 2.0, "some balconies, not all")
	assert_ne(laundry, FacadeLife.pick(balconies, FacadeLife.LAUNDRY_SHARE, BLOCK.seed + 1, 1), "another block hangs washing elsewhere")
	assert_ne(laundry, FacadeLife.pick(balconies, FacadeLife.LAUNDRY_SHARE, BLOCK.seed, 2), "flowers are not just where the washing is")


func test_block_life_is_multimeshes_that_fade_early() -> void:
	var life := _block(BLOCK).get_node("Life")
	for name: String in ["Aerials", "Dishes", "Flowers"]:
		var mmi: MultiMeshInstance3D = life.get_node(name)
		assert_gt(mmi.multimesh.instance_count, 0, name)
		assert_eq(mmi.visibility_range_end, FacadeLife.RANGE, name)
	assert_lt(FacadeLife.RANGE, BuildingBuilder.DETAIL_RANGE, "gone before the impostor takes over")
	var cloth: MultiMeshInstance3D = life.get_node("Laundry0")
	assert_same(cloth.multimesh.mesh.surface_get_material(0), Wind.cloth_material(), "washing sways in the wind")


func test_block_graffiti_sits_on_the_ground_floor_walls_clear_of_doors() -> void:
	var size := _size(BLOCK)
	var spots := BuildingBuilder.block_graffiti(size, true, BLOCK.entrances, BLOCK.seed)
	assert_eq(spots.size(), BuildingBuilder.GRAFFITI_PER_BLOCK)
	for s: Dictionary in spots:
		var c: Vector3 = s.centre
		assert_almost_eq(absf(c.z), size.z / 2.0 + 0.02, 0.001, "just off a long wall")
		assert_eq(signf(c.z), s.normal.z, "facing out of that wall")
		assert_gt(c.y - s.width / 4.0, BuildingBuilder.PLINTH_HEIGHT, "above the plinth")
		assert_lt(c.y + s.width / 4.0, BuildingBuilder.FLOOR_HEIGHT + 0.5, "within reach of a spray can")
		assert_lt(absf(c.x) + s.width / 2.0, size.x / 2.0, "on the wall, not past its corner")
		if c.z > 0.0:
			for i in BLOCK.entrances:
				var door := -size.x / 2.0 + size.x * (i + 0.5) / BLOCK.entrances
				assert_gt(absf(c.x - door), s.width / 2.0 + 2.0, "clear of door %d and its notice board" % i)


func test_garage_graffiti_is_on_the_doors() -> void:
	var size := Vector3(72, 2.6, 7)
	var spots := BuildingBuilder.garage_graffiti(size, 1)
	assert_gt(spots.size(), 0)
	for s: Dictionary in spots:
		assert_almost_eq(s.centre.z, size.z / 2.0 + 0.03, 0.001)
		assert_lt(s.width, BuildingBuilder.GARAGE_WIDTH, "fits on one door")
		assert_lt(s.centre.y + s.width / 4.0, size.y, "below the roof slab")
