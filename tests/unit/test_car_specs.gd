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
