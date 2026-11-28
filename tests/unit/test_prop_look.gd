extends GutTest


func _tree(seed: int) -> StaticBody3D:
	var tree := PropBuilder.build({kind = &"tree", pos = Vector2.ZERO, rot = 0.0, seed = seed})
	autofree(tree)
	return tree


func test_tree_crown_is_cutout_cards() -> void:
	var crown: MeshInstance3D = _tree(0).get_node("Crown")
	var mat := crown.mesh.surface_get_material(0) as ShaderMaterial
	var code := mat.shader.code
	assert_string_contains(code, "ALPHA_SCISSOR_THRESHOLD", "leaves are cut out, not blended")
	assert_string_contains(code, "cull_disabled", "cards show from both sides")
	assert_string_contains(code, "COLOR.rgb", "vertex colour shades the crown")
	assert_not_null(mat.get_shader_parameter(&"albedo_tex"))
	assert_gt(crown.mesh.get_faces().size() / 3, 24, "several clusters of crossed cards")


func test_crown_sits_above_the_trunk_and_is_wide() -> void:
	for seed in 8:
		var tree := _tree(seed)
		var crown := (tree.get_node("Crown") as MeshInstance3D).get_aabb()
		var wood := (tree.get_node("Trunk") as MeshInstance3D).get_aabb()
		assert_gt(crown.position.y, 1.8, "seed %d: head room under the crown" % seed)
		assert_between(crown.size.x, 3.0, 8.0, "seed %d crown width" % seed)
		assert_gt(wood.end.y, crown.position.y, "seed %d: branches reach into the crown" % seed)


func test_trunk_collides_but_crown_does_not() -> void:
	var tree := _tree(3)
	var shapes := tree.get_children().filter(func(n: Node) -> bool: return n is CollisionShape3D)
	assert_eq(shapes.size(), 1)
	assert_lt((shapes[0].shape as CylinderShape3D).radius, 0.4)


func test_same_seed_same_tree() -> void:
	var a := (_tree(5).get_node("Crown") as MeshInstance3D).mesh.get_faces()
	var b := (_tree(5).get_node("Crown") as MeshInstance3D).mesh.get_faces()
	assert_eq(a, b)


func test_street_furniture_is_one_mesh_with_a_surface_per_material() -> void:
	for kind: StringName in [&"lamp", &"bench", &"climbing_frame", &"carpet_beater", &"kiosk", &"tram_stop",
			&"bin", &"container_bay", &"phone_booth", &"poster_column", &"bike_rack", &"sign", &"market_stall", &"washing_line", &"modern_lamp", &"bus_stop"]:
		var prop := PropBuilder.build({kind = kind, pos = Vector2.ZERO, rot = 0.0, seed = 0})
		autofree(prop)
		var meshes := prop.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D)
		assert_eq(meshes.size(), 1, "%s merged" % kind)
		var mesh: Mesh = meshes[0].mesh
		var mats := {}
		for s in mesh.get_surface_count():
			mats[mesh.surface_get_material(s)] = true
		assert_eq(mats.size(), mesh.get_surface_count(), "%s: one surface per material" % kind)
		var expected := PropBuilder.LARGE_PROP_RANGE if kind in PropBuilder.LARGE_PROPS else PropBuilder.SMALL_PROP_RANGE
		assert_eq(meshes[0].visibility_range_end, expected, "%s fades out far away" % kind)


func test_lamp_keeps_its_night_glow_after_merging() -> void:
	var lamp := PropBuilder.build({kind = &"lamp", pos = Vector2.ZERO, rot = 0.0, seed = 0})
	autofree(lamp)
	var mesh: Mesh = (lamp.get_node("Mesh") as MeshInstance3D).mesh
	var found := false
	for s in mesh.get_surface_count():
		found = found or mesh.surface_get_material(s) == PropBuilder.lamp_glow()
	assert_true(found)


func test_props_that_look_alike_share_one_mesh() -> void:
	var build := func(kind: StringName, seed: int) -> Mesh:
		var prop := PropBuilder.build({kind = kind, pos = Vector2.ZERO, rot = 0.0, seed = seed})
		autofree(prop)
		return (prop.get_node("Mesh") as MeshInstance3D).mesh
	assert_same(build.call(&"lamp", 1), build.call(&"lamp", 2), "every lamp reuses one merged mesh")
	assert_same(build.call(&"climbing_frame", 0), build.call(&"climbing_frame", PropBuilder.PAINTS.size()), "same paint, same mesh")
	assert_ne(build.call(&"climbing_frame", 0), build.call(&"climbing_frame", 1), "another paint gets its own mesh")
	assert_ne(build.call(&"kiosk", 0), build.call(&"lamp", 0))


func test_trunk_and_crown_bend_alike_in_the_wind() -> void:
	var tree := _tree(2)
	var crown: ShaderMaterial = (tree.get_node("Crown") as MeshInstance3D).mesh.surface_get_material(0)
	var trunk: ShaderMaterial = (tree.get_node("Trunk") as MeshInstance3D).mesh.surface_get_material(0)
	for code: String in [crown.shader.code, trunk.shader.code]:
		assert_string_contains(code, "tree_bend(VERTEX", "both run the same bend")
	for param: StringName in [&"sway", &"reference_height"]:
		assert_eq(crown.get_shader_parameter(param), trunk.get_shader_parameter(param), param)
	assert_same(crown, (_tree(2 + 3).get_node("Crown") as MeshInstance3D).mesh.surface_get_material(0), "trees share their leaf material")


func test_lamp_throws_a_dim_additive_pool_of_light_at_night() -> void:
	var lamp := PropBuilder.build({kind = &"lamp", pos = Vector2.ZERO, rot = 0.0, seed = 0})
	autofree(lamp)
	var mesh: Mesh = (lamp.get_node("Mesh") as MeshInstance3D).mesh
	var mats := []
	for s in mesh.get_surface_count():
		mats.append(mesh.surface_get_material(s))
	for mat: StandardMaterial3D in [PropBuilder.pool_material(), PropBuilder.cone_material()]:
		assert_has(mats, mat, "merged into the lamp, so it fades with it")
		assert_eq(mat.blend_mode, BaseMaterial3D.BLEND_MODE_ADD)
		assert_eq(mat.albedo_color, Color.BLACK, "adds nothing by day")
		assert_true(mat.disable_fog)
	NightLights.apply(1.0)
	assert_lt(PropBuilder.pool_material().emission_energy_multiplier, 1.0, "never blooms past HDR 1.0")
	assert_gt(PropBuilder.pool_material().emission_energy_multiplier, 0.0, "glows at night")
	NightLights.apply(0.0)
	assert_eq(PropBuilder.pool_material().emission_energy_multiplier, 0.0)


func test_each_road_sign_is_its_own_look() -> void:
	var meshes := {}
	for seed in PropBuilder.SIGNS.size():
		var sign := PropBuilder.build({kind = &"sign", pos = Vector2.ZERO, rot = 0.0, seed = seed})
		autofree(sign)
		meshes[(sign.get_node("Mesh") as MeshInstance3D).mesh] = true
	assert_eq(meshes.size(), PropBuilder.SIGNS.size())


func test_give_way_triangle_points_down() -> void:
	var sign := PropBuilder.build({kind = &"sign", pos = Vector2.ZERO, rot = 0.0, seed = PropBuilder.SIGNS.find(&"give_way")})
	autofree(sign)
	var mesh: Mesh = (sign.get_node("Mesh") as MeshInstance3D).mesh
	for s in mesh.get_surface_count():
		if mesh.surface_get_material(s) == MeshKit.flat(PropBuilder.SIGN_WHITE):
			var verts: PackedVector3Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			var low := INF
			var high := -INF
			var lows := 0
			for v in verts:
				low = minf(low, v.y)
				high = maxf(high, v.y)
			for v in verts:
				if is_equal_approx(v.y, low):
					lows += 1
			assert_eq(lows, verts.size() / 3, "one corner at the bottom, in every triangle")
			return
	fail_test("no white face on the give-way sign")


func test_a_market_stall_canopy_stops_the_camera_but_not_a_walker() -> void:
	var stall := PropBuilder.build({kind = &"market_stall", pos = Vector2.ZERO, rot = 0.0, seed = 0})
	autofree(stall)
	var canopy := false
	var at_head := false
	for shape: CollisionShape3D in stall.find_children("*", "CollisionShape3D", true, false):
		var half: Vector3 = (shape.shape as BoxShape3D).size / 2.0
		var box := AABB(shape.position - half, half * 2.0)
		canopy = canopy or box.has_point(Vector3(0, 2.4, -0.5))
		at_head = at_head or box.has_point(Vector3(0, Player.HEIGHT, -0.5))
	assert_true(canopy, "the spring arm meets the canopy")
	assert_false(at_head, "someone standing under it fits")


func test_merging_keeps_parts_built_differently_that_share_a_material() -> void:
	var parent := Node3D.new()
	autofree(parent)
	var mat := MeshKit.flat(Color("808080"))
	MeshKit.add_box(parent, "Box", Vector3.ONE, Vector3(-3, 0, 0), mat)
	var cyl := CylinderMesh.new()
	cyl.material = mat
	MeshKit.add_mesh(parent, "Cylinder", cyl, Vector3(3, 0, 0))
	var merged := MeshKit.merge_children(parent)
	assert_eq(merged.mesh.get_surface_count(), 1, "one surface for the one material")
	var box := merged.mesh.get_aabb()
	assert_lt(box.position.x, -3.0, "the box is still there")
	assert_gt(box.end.x, 3.0, "and so is the cylinder")


func test_the_plague_column_stands_on_its_steps() -> void:
	var column := PropBuilder.build({kind = &"column", pos = Vector2.ZERO, rot = 0.0, seed = 0})
	autofree(column)
	var box := (column.get_node("Mesh") as MeshInstance3D).get_aabb()
	assert_almost_eq(box.position.y, 0.0, 0.05, "down to the ground")
	assert_gt(box.size.x, 6.0, "the stepped base and its balustrade")


func test_shipping_containers_stack_and_come_in_colours() -> void:
	var build := func(seed: int, tiers: int) -> StaticBody3D:
		var prop := PropBuilder.build({kind = &"shipping_container", pos = Vector2.ZERO, rot = 0.0, seed = seed, tiers = tiers})
		autofree(prop)
		return prop
	var one: StaticBody3D = build.call(0, 1)
	var three: StaticBody3D = build.call(0, 3)
	var height := func(body: StaticBody3D) -> float: return (body.get_node("Mesh") as MeshInstance3D).mesh.get_aabb().end.y
	assert_almost_eq(height.call(one), PropBuilder.CONTAINER_SIZE.y, 0.1, "one box high")
	assert_almost_eq(height.call(three), PropBuilder.CONTAINER_SIZE.y * 3.0, 0.1, "three boxes high")
	var shapes := three.get_children().filter(func(c: Node) -> bool: return c is CollisionShape3D)
	assert_eq(shapes.size(), 1)
	var shape: BoxShape3D = (shapes[0] as CollisionShape3D).shape
	assert_almost_eq(shape.size.y, PropBuilder.CONTAINER_SIZE.y * 3.0, 0.01, "the whole stack is solid")
	var mesh := func(body: StaticBody3D) -> Mesh: return (body.get_node("Mesh") as MeshInstance3D).mesh
	assert_ne(mesh.call(build.call(0, 1)), mesh.call(build.call(1, 1)), "another seed, another colour")
	assert_same(mesh.call(build.call(0, 1)), mesh.call(build.call(PropBuilder.CONTAINER_COLOURS.size(), 1)), "same colour and height share a mesh")
