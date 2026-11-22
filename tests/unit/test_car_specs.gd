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
