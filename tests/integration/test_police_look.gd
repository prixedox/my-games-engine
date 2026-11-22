extends GutTest


func test_police_car_has_light_bar_and_meta() -> void:
	var car := CarBuilder.build_police(1)
	add_child_autofree(car)
	assert_true(car.has_meta("police"))
	assert_eq(car.kind, &"lidovka")
	assert_eq(car.lights.size(), 2)


func test_siren_blinks() -> void:
	var car := CarBuilder.build_police(1)
	add_child_autofree(car)
	car.siren = true
	var seen_on := false
	var seen_off := false
	for i in 40:
		await wait_physics_frames(1)
		await wait_process_frames(1)
		if car.lights[0].visible:
			seen_on = true
		else:
			seen_off = true
	assert_true(seen_on and seen_off, "the light bar blinks")
	car.siren = false
	await wait_process_frames(2)
	assert_false(car.lights[0].visible or car.lights[1].visible, "dark with the siren off")


func test_officer_has_cap() -> void:
	var body := BodyMesh.build_officer(3)
	add_child_autofree(body)
	assert_not_null(body.find_child("Cap", true, false), "the cap rides on the skeleton")
	assert_eq(body.get_meta("outfit"), &"uniform")
