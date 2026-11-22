extends GutTest
## How people look: variety per seed, shared meshes, the triangle budget, and a face
## painted where the head is modelled.


func _tris(mesh: Mesh) -> int:
	var n := 0
	for s in mesh.get_surface_count():
		n += (mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return n


func _person_tris(body: BodyMesh) -> int:
	var n := 0
	for mi: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		n += _tris(mi.mesh)
	return n


func test_seeds_give_both_sexes_every_build_and_a_spread_of_heights() -> void:
	var women := 0
	var builds := {}
	var men_height := 0.0
	var women_height := 0.0
	for seed in 100:
		var female := BodyMesh.is_female(seed)
		women += 1 if female else 0
		builds[BodyMesh.build_for(seed)] = true
		var h := BodyMesh.height_for(seed)
		assert_between(h, 0.9, 1.06, "seed %d height" % seed)
		if female:
			women_height += h
		else:
			men_height += h
	assert_between(women, 25, 55, "some women, mostly men")
	assert_eq(builds.size(), BodyParts.Build.size(), "thin, average and heavy all appear")
	assert_lt(women_height / women, men_height / (100 - women), "women are shorter on average")


func test_women_and_men_dress_and_wear_their_hair_differently() -> void:
	for seed in 60:
		if BodyMesh.is_female(seed):
			assert_has(BodyMesh.WOMEN_HAIRS, BodyMesh.hair_for(seed))
		else:
			assert_ne(BodyMesh.outfit_for(seed), &"skirt", "seed %d: no skirts for men" % seed)
			assert_has(BodyMesh.MEN_HAIRS, BodyMesh.hair_for(seed))


func test_a_skirt_comes_with_its_skirt_mesh() -> void:
	var seed := 0
	while BodyMesh.outfit_for(seed) != &"skirt":
		seed += 1
	var body := BodyMesh.build(seed)
	assert_not_null(body.find_child("Skirt", true, false))
	body.free()


func test_people_who_look_alike_share_one_body_mesh() -> void:
	var a := BodyParts.body(false, BodyParts.Build.AVERAGE, &"tracksuit")
	var b := BodyParts.body(false, BodyParts.Build.AVERAGE, &"tracksuit")
	assert_same(a, b)
	assert_not_same(a, BodyParts.body(false, BodyParts.Build.HEAVY, &"tracksuit"))


func test_triangle_budget_per_person() -> void:
	var most := 0
	for seed in 24:
		var body := BodyMesh.build(seed)
		most = maxi(most, _person_tris(body))
		body.free()
	var officer := BodyMesh.build_officer(1)
	most = maxi(most, _person_tris(officer))
	officer.free()
	assert_lt(most, 9000, "nearest LOD stays inside the budget")
	assert_gt(most, 4000, "and is detailed enough to bother")


func test_body_surfaces_keep_their_order() -> void:
	var mesh := BodyParts.body(true, BodyParts.Build.THIN, &"skirt")
	assert_eq(mesh.get_surface_count(), BodyParts.Surface.size())


func test_the_painted_eyes_sit_in_the_modelled_sockets() -> void:
	var img := PersonTex.face_image(0, false, 0, 0, Color("4a3423"), 0, false)
	var size := img.get_width()
	# Find the texel nearest the right eye's centre by scanning the head's own layout.
	var best := Vector2i.ZERO
	var best_d := INF
	for row in size:
		for col in range(size / 4, size * 3 / 4):
			var p := HeadShape.base((col + 0.5) / size, (row + 0.5) / size, false)
			var d := Vector2(p.x - HeadShape.EYE_X, p.y - HeadShape.EYE_Y).length()
			if p.z < 0.0 and d < best_d:
				best_d = d
				best = Vector2i(col, row)
	assert_lt(img.get_pixelv(best).get_luminance(), 0.2, "a dark pupil at the eye centre")
	var u := (best.x + 0.5) / size
	var v := (best.y + 0.5) / size
	var socket := HeadShape.point(u, v, false) - HeadShape.base(u, v, false)
	assert_gt(socket.z, 0.003, "the eye sits back in a socket (+Z is into the head)")
	var nose := HeadShape.point(0.5, (best.y + 18.5) / size, false) - HeadShape.base(0.5, (best.y + 18.5) / size, false)
	assert_lt(nose.z, -0.008, "the nose stands out below the eyes")


func test_older_faces_are_lined_and_stubble_darkens_the_jaw() -> void:
	var young := PersonTex.face_image(1, false, 0, 0, Color("1e1a18"), 0, false)
	var old := PersonTex.face_image(1, false, 2, 1, Color("1e1a18"), 0, false)
	var differs := 0
	var darker := 0
	for row in young.get_height():
		for col in young.get_width():
			var a := young.get_pixel(col, row).get_luminance()
			var b := old.get_pixel(col, row).get_luminance()
			if absf(a - b) > 0.02:
				differs += 1
				darker += 1 if b < a else 0
	assert_gt(differs, 500, "wrinkles and stubble change the face")
	assert_gt(darker, differs * 0.8, "and they darken it")
