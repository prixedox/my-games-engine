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
