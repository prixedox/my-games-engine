extends GutTest


func before_each() -> void:
	TexCache.clear()


func test_cache_returns_same_instance() -> void:
	var a := TexCache.texture(&"asphalt", 3)
	var b := TexCache.texture(&"asphalt", 3)
	assert_same(a, b)
	assert_eq(TexCache.generated_count(), 1)


func test_material_uses_texture() -> void:
	var mat := TexCache.material(&"brick", 2, Vector3(2, 3, 1))
	assert_same(mat.albedo_texture, TexCache.texture(&"brick", 2))
	assert_eq(mat.uv1_scale, Vector3(2, 3, 1))


func test_a_game_registers_its_own_kind() -> void:
	TexCache.register(&"test_regolith", func(seed: int) -> Image:
		var img := Image.create(8, 8, false, Image.FORMAT_RGB8)
		img.fill(Color(seed / 10.0, 0.4, 0.3))
		return img)
	var tex := TexCache.texture(&"test_regolith", 5)
	assert_not_null(tex)
	assert_almost_eq(tex.get_image().get_pixel(0, 0).r, 0.5, 0.01, "drawn by the game's recipe")
	assert_same(TexCache.texture(&"test_regolith", 5), tex, "made once")


func test_wall_textures_come_with_relief() -> void:
	for kind: StringName in [&"render_grime", &"block_wall", &"corrugated_wall"]:
		var tex := TexCache.texture(kind, 0)
		assert_eq(tex.get_height(), TexGen.WALL_TEX_HEIGHT, "%s is a storey-tall tile" % kind)
		assert_not_null(TexCache.normal(kind, 0, 2.0))
	var mat := ModernBuilder.material(&"metal")
	assert_true(mat.normal_enabled)


func test_a_grounded_box_meets_the_ground_with_the_texture_foot() -> void:
	var parts := MeshParts.new()
	TownBuilder.grounded_box(parts, Vector3(4, 3, 2), Vector3.ZERO, Color.WHITE)
	for i in parts.vertices.size():
		var p: Vector3 = parts.vertices[i]
		if parts.normals[i].y == 0.0:
			# Bottom edge at v = 1, the top 3 m (of an 8 m tile) higher.
			assert_almost_eq(parts.uvs[i].y, 1.0 if p.y < 0.01 else 1.0 - 3.0 / 8.0, 0.001)
