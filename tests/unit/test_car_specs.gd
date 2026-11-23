extends GutTest


func test_all_kinds_validate() -> void:
	for kind: StringName in CarSpecs.KINDS:
		assert_eq(CarSpecs.validate(CarSpecs.get_spec(kind)), "", "kind %s" % kind)


func test_unknown_kind_errors() -> void:
	assert_eq(CarSpecs.get_spec(&"porsche"), {})
	assert_push_error("unknown car 'porsche'")


func test_validate_catches_missing_key() -> void:
	var spec := CarSpecs.get_spec(&"lidovka")
	spec.erase("mass")
	assert_string_contains(CarSpecs.validate(spec), "mass")


func test_validate_catches_wheelbase_longer_than_body() -> void:
	var spec := CarSpecs.get_spec(&"lidovka")
	spec.wheelbase = 9.0
	assert_string_contains(CarSpecs.validate(spec), "wheelbase")


func test_two_stroke_is_slowest() -> void:
	var slowest: float = CarSpecs.get_spec(&"dvoutaktka").top_speed
	for kind: StringName in [&"lidovka", &"hranatka"]:
		assert_gt(CarSpecs.get_spec(kind).top_speed, slowest)


## A game's own car: an estate-car shape on the lidovka's numbers, front-engined with a black bumper.
func _modern() -> Dictionary:
	var spec := CarSpecs.get_spec(&"hranatka")
	spec.name = "Test Estate"
	spec.mass = 1450.0
	spec.body = Vector3(1.8, 0.8, 4.6)
	spec.wheelbase = 2.75
	spec.track = 1.55
	spec.style.grille = &"slats"
	return spec


func test_a_registered_car_is_listed_and_builds() -> void:
	assert_true(CarSpecs.register(&"test_estate", _modern()))
	assert_has(CarSpecs.kinds(), &"test_estate")
	assert_has(CarSpecs.kinds(), &"lidovka", "the built-in cars stay")
	var car := CarBuilder.build(&"test_estate", 3)
	autofree(car)
	assert_not_null(car)
	assert_eq(car.spec.name, "Test Estate")


func test_a_broken_car_is_refused_with_the_reason() -> void:
	var spec := _modern()
	spec.style.erase("grille")
	assert_string_contains(CarSpecs.validate(spec), "grille")
	spec = _modern()
	spec.engine = &"diesel"
	assert_string_contains(CarSpecs.validate(spec), "engine")


func test_a_modern_look_builds_with_painted_bumpers() -> void:
	var spec := _modern()
	spec.style.bumper = &"body"
	spec.style.head = &"slim"
	spec.style.paint = &"car_paint_modern"
	spec.style.rim_radius = 0.24
	spec.shape.shoulder = 0.18
	assert_true(CarSpecs.register(&"test_modern", spec))
	var car := CarBuilder.build(&"test_modern", 4)
	autofree(car)
	var bumpers: MeshInstance3D = car.get_node("Bumpers")
	assert_not_null(bumpers, "painted bumpers are their own mesh")
	assert_same(bumpers.material_override, car.body_mesh.get_surface_override_material(0), "in the car's paint")
	CarBuilder.repaint(car, 2)
	assert_same(bumpers.material_override, car.body_mesh.get_surface_override_material(0), "and repainted with it")


func test_unknown_bumper_head_or_rim_size_is_refused() -> void:
	var spec := _modern()
	spec.style.bumper = &"gold"
	assert_string_contains(CarSpecs.validate(spec), "bumper")
	spec = _modern()
	spec.style.head = &"pop_up"
	assert_string_contains(CarSpecs.validate(spec), "headlamps")
	spec = _modern()
	spec.style.rim_radius = 0.29
	assert_string_contains(CarSpecs.validate(spec), "rim radius")
