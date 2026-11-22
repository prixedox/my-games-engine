extends GutTest

const KINDS := [&"panel_facade_lit", &"car_paint", &"coat", &"denim", &"police_paint", &"uniform", 
	&"panel_facade", &"panel_side", &"asphalt", &"pavement", &"concrete", &"grass",
	&"brick", &"garage_door", &"tracksuit", &"bark", &"leaves", &"shop_sign",
	&"grass_tuft", &"ground_decals", &"litter", &"worn_path", &"light_pool", &"posters", &"graffiti",
	&"cobbles", &"gravel", &"rail_bed",
	&"town_facade", &"town_facade_lit", &"town_plinth", &"roof_tiles", &"town_signs",
	&"corrugated", &"chain_link",
]


func _mean_luminance(img: Image, rect: Rect2i) -> float:
	var total := 0.0
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			total += img.get_pixel(x, y).get_luminance()
	return total / float(rect.get_area())


func test_same_seed_same_pixels() -> void:
	for kind: StringName in KINDS:
		assert_eq(TexGen.make(kind, 7).get_data(), TexGen.make(kind, 7).get_data(), "kind %s" % kind)


func test_different_seed_differs() -> void:
	assert_ne(TexGen.make(&"panel_facade", 1).get_data(), TexGen.make(&"panel_facade", 2).get_data())


func test_sizes_in_range() -> void:
	for kind: StringName in KINDS:
		var img := TexGen.make(kind, 3)
		assert_eq(img.get_width(), img.get_height(), "kind %s square" % kind)
		assert_between(img.get_width(), 64, 256, "kind %s size" % kind)
		assert_true(is_equal_approx(log(img.get_width()) / log(2.0), roundf(log(img.get_width()) / log(2.0))), "kind %s power of two" % kind)


func test_facade_has_dark_windows() -> void:
	var img := TexGen.make(&"panel_facade", 5)
	img.clear_mipmaps()
	var win: Rect2i = TexGen.FACADE_WINDOW_RECT
	assert_lt(_mean_luminance(img, win), 0.35)
	var slab := Rect2i(win.position.x, 4, win.size.x, win.position.y - 12)
	assert_gt(_mean_luminance(img, slab), 0.45)


func test_unknown_kind_errors() -> void:
	assert_null(TexGen.make(&"nope", 0))
	assert_push_error("unknown kind 'nope'")


func test_car_paint_kind() -> void:
	var img := TexGen.make(&"car_paint", 0)
	img.clear_mipmaps()
	assert_eq(img.get_width(), 128)
	var bottom := _mean_luminance(img, Rect2i(0, 124, 128, 4))
	var middle := _mean_luminance(img, Rect2i(0, 60, 128, 4))
	assert_gt(absf(bottom - middle), 0.05, "rust band at the bottom")


func _cell_lit(img: Image, cx: int, cy: int) -> bool:
	var win := TexGen.lit_window(cx, cy)
	return img.get_pixelv(win.position + win.size / 2).get_luminance() > 0.3


func test_some_windows_lit() -> void:
	var lit := 0
	var total := 0
	for seed in 8:
		var img := TexGen.make(&"panel_facade_lit", seed)
		img.clear_mipmaps()
		var tile_lit := 0
		for cy in TexGen.LIT_CELLS:
			for cx in TexGen.LIT_CELLS:
				tile_lit += int(_cell_lit(img, cx, cy))
		var share := float(tile_lit) / (TexGen.LIT_CELLS * TexGen.LIT_CELLS)
		assert_between(share, 0.2, 0.5, "seed %d: every mask lights about a third, not most windows" % seed)
		lit += tile_lit
		total += TexGen.LIT_CELLS * TexGen.LIT_CELLS
	assert_between(float(lit) / total, 0.28, 0.42)


func test_facade_lit_mask_matches_windows() -> void:
	var img := TexGen.make(&"panel_facade_lit", 3)
	img.clear_mipmaps()
	var cell := TexGen.FACADE_SIZE / TexGen.LIT_CELLS
	for cy in TexGen.LIT_CELLS:
		for cx in TexGen.LIT_CELLS:
			var win := TexGen.lit_window(cx, cy)
			# The lit window sits where the facade's window is, scaled to the mask's cell.
			assert_eq(win.position, Vector2i(cx * cell, cy * cell) + TexGen.FACADE_WINDOW_RECT.position * cell / TexGen.FACADE_CELL)
			# A slab pixel above each window is never lit.
			assert_lt(img.get_pixel(win.position.x + 2, cy * cell + 1).get_luminance(), 0.01)


func test_leaves_are_cutout_cards() -> void:
	var img := TexGen.make(&"leaves", 1)
	assert_eq(img.get_format(), Image.FORMAT_RGBA8)
	var clear := 0
	var solid := 0
	for y in img.get_height():
		for x in img.get_width():
			var a := img.get_pixel(x, y).a
			clear += int(a < 0.1)
			solid += int(a > 0.9)
	var area := img.get_width() * img.get_height()
	assert_gt(clear, area / 5, "gaps between the leaves")
	assert_gt(solid, area / 3, "enough leaves to read as foliage")
	assert_gt(img.get_pixel(img.get_width() / 2, img.get_height() / 2).a, 0.9, "dense in the middle")


func test_number_plate_is_light_text_on_black() -> void:
	var img := TexGen.make(&"number_plate", 3)
	assert_eq(img.get_data(), TexGen.make(&"number_plate", 3).get_data(), "deterministic")
	img.clear_mipmaps()
	assert_eq(Vector2i(img.get_width(), img.get_height()), TexGen.PLATE_SIZE)
	var inside := _mean_luminance(img, Rect2i(4, 4, TexGen.PLATE_SIZE.x - 8, TexGen.PLATE_SIZE.y - 8))
	assert_between(inside, 0.1, 0.5, "black plate with white characters")
	assert_gt(_mean_luminance(img, Rect2i(0, 0, TexGen.PLATE_SIZE.x, 1)), 0.8, "white border")
