extends GutTest


func _car(kind: StringName) -> Car:
	var car := CarBuilder.build(kind, 1)
	autofree(car)
	return car


func _highest_y_near(mesh: Mesh, z: float, within: float) -> float:
	var top := -INF
	for v: Vector3 in mesh.get_faces():
		if absf(v.z - z) < within:
			top = maxf(top, v.y)
	return top


func test_body_fills_its_spec_box() -> void:
	for kind: StringName in CarSpecs.KINDS:
		var car := _car(kind)
		var body: Vector3 = car.spec.body
		var aabb := car.body_mesh.get_aabb()
		assert_almost_eq(aabb.size, body, Vector3.ONE * 0.03, "%s body size" % kind)
		assert_almost_eq(car.body_mesh.position.y + aabb.position.y, CarBuilder.CLEARANCE, 0.03, "%s sits on its clearance" % kind)


func test_nose_and_tail_slope_down() -> void:
	for kind: StringName in CarSpecs.KINDS:
		var car := _car(kind)
		var body: Vector3 = car.spec.body
		var mesh := car.body_mesh.mesh
		var mid := mesh.get_aabb().end.y
		assert_lt(_highest_y_near(mesh, -body.z / 2.0, 0.02), mid - 0.1, "%s nose is lower than the hood line" % kind)
		assert_lt(_highest_y_near(mesh, body.z / 2.0, 0.02), mid - 0.05, "%s tail is lower than the deck" % kind)


func test_cabin_roof_at_spec_height() -> void:
	for kind: StringName in CarSpecs.KINDS:
		var car := _car(kind)
		var cabin: MeshInstance3D = car.get_node("Cabin")
		var aabb := cabin.get_aabb()
		var top: float = CarBuilder.CLEARANCE + car.spec.body.y + car.spec.cabin.y
		assert_almost_eq(cabin.position.y + aabb.end.y, top, 0.03, "%s roof height" % kind)
		assert_lt(aabb.size.x, car.spec.body.x, "%s greenhouse inside the body's width" % kind)


func _colours(mesh: Mesh, surface: int) -> Array:
	var seen := {}
	for c: Color in mesh.surface_get_arrays(surface)[Mesh.ARRAY_COLOR]:
		seen[c.to_html()] = true
	return seen.keys()


func test_every_wheel_shows_a_rim_with_holes() -> void:
	for kind: StringName in CarSpecs.KINDS:
		var car := _car(kind)
		for w in car.wheels:
			var wheel: MeshInstance3D = w.get_node("Wheel")
			var colours := _colours(wheel.mesh, 0)
			assert_has(colours, (CarSpecs.get_spec(kind).style.rim as Color).to_html(), "%s %s rim" % [kind, w.name])
			assert_has(colours, CarParts.DARK.to_html(), "%s %s holes in the rim" % [kind, w.name])


func test_wheels_sit_just_proud_of_the_flank() -> void:
	var car := _car(&"lidovka")
	for w in car.wheels:
		var wheel: MeshInstance3D = w.get_node("Wheel")
		var aabb := wheel.get_aabb()
		var outer := absf(w.position.x + wheel.position.x) + CarParts.TYRE_WIDTH / 2.0
		assert_almost_eq(outer, car.spec.body.x / 2.0 + CarParts.WHEEL_PROUD, 0.01, "%s tyre wall" % w.name)
		assert_almost_eq(aabb.size.y, CarParts.TYRE_RADIUS * 2.0, 0.01)


func test_front_doors_hinge_at_their_front_edge() -> void:
	for kind: StringName in CarSpecs.KINDS:
		var car := _car(kind)
		assert_eq(car.doors.size(), 2, "%s front doors" % kind)
		for door in car.doors:
			var aabb := door.get_aabb()
			# Door space starts at the hinge, so the whole door lies behind it.
			assert_gte(aabb.position.z, -0.001, "%s %s lies behind its hinge" % [kind, door.name])
			assert_gt(aabb.size.z, 0.6, "%s %s is door length" % [kind, door.name])


func test_cabin_leaves_the_front_side_windows_to_the_doors() -> void:
	var car := _car(&"hranatka")
	var glass := (car.get_node("Cabin") as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var half_l: float = car.spec.cabin.z / 2.0
	var z0 := -half_l + CarBuilder.SCREEN_INSET + CarBuilder.PILLAR
	var z1 := -CarBuilder.PILLAR
	var in_window := 0
	for i in range(0, glass.size(), 3):
		var mid := (glass[i] + glass[i + 1] + glass[i + 2]) / 3.0
		if mid.z > z0 and mid.z < z1 and absf(mid.x) > car.spec.cabin.x * 0.3:
			in_window += 1
	assert_eq(in_window, 0, "no cabin glass where the door windows sit")
	var door_glass := car.doors[0].mesh.surface_get_arrays(CarParts.DoorSurface.GLASS)[Mesh.ARRAY_VERTEX] as PackedVector3Array
	assert_eq(door_glass.size(), 6, "the door carries its window")


func test_trim_carries_a_plate_per_car() -> void:
	var a := _car(&"lidovka")
	var b := CarBuilder.build(&"lidovka", 2)
	autofree(b)
	var plate_a: Material = (a.get_node("Trim") as MeshInstance3D).get_surface_override_material(CarParts.Trim.PLATE)
	var plate_b: Material = (b.get_node("Trim") as MeshInstance3D).get_surface_override_material(CarParts.Trim.PLATE)
	assert_not_null(plate_a)
	assert_ne(plate_a, plate_b, "neighbouring seeds get different plates")


func test_cars_of_a_kind_share_their_meshes() -> void:
	var a := _car(&"dvoutaktka")
	var b := CarBuilder.build(&"dvoutaktka", 5)
	autofree(b)
	for part in ["Body", "Cabin", "Trim", "Lamps", "DoorLeft"]:
		assert_same((a.get_node(part) as MeshInstance3D).mesh, (b.get_node(part) as MeshInstance3D).mesh, part)


func test_parked_car_lamps_are_dark() -> void:
	var car := _car(&"hranatka")
	assert_same(car.lamps.mesh.surface_get_material(CarParts.Lamp.HEAD), CarParts.lens(CarParts.Lamp.HEAD, CarParts.Look.DARK))
	assert_false(car.pool.visible, "no headlight pool on a parked car")
