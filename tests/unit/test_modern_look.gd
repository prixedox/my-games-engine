extends GutTest

const FRONTS: Array[Vector2] = [Vector2(0, 1), Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0)]


## A spec of `kind` at the smallest size it builds in comfortably, turned to face `front`.
func _spec(kind: StringName, front: Vector2) -> Dictionary:
	var along_back: Vector2 = Vector2(56, 44) if kind == &"modern_block" else ModernBuilder.MIN_SIZE[kind] + Vector2(4, 2)
	var size := along_back if absf(front.y) > 0.5 else Vector2(along_back.y, along_back.x)
	var spec := {kind = kind, rect = Rect2(Vector2(100, 100), size), front = front, seed = 7}
	if kind == &"modern_block":
		spec.floors = 5
	if kind == &"office_tower":
		spec.floors = 16
	return spec


func _build(spec: Dictionary) -> StaticBody3D:
	var b := ModernBuilder.build(spec)
	add_child_autofree(b)
	return b


## True when a point (layout x, height, layout z) is inside any of `body`'s box colliders.
func _solid_at(body: StaticBody3D, at: Vector3) -> bool:
	for shape: CollisionShape3D in body.find_children("*", "CollisionShape3D", true, false):
		if shape.disabled or not shape.shape is BoxShape3D:
			continue
		var local := shape.global_transform.affine_inverse() * at
		var half: Vector3 = (shape.shape as BoxShape3D).size / 2.0
		if absf(local.x) <= half.x and absf(local.y) <= half.y and absf(local.z) <= half.z:
			return true
	return false


func test_every_kind_builds_inside_its_footprint_whichever_way_it_faces() -> void:
	for kind: StringName in ModernBuilder.KINDS:
		for front: Vector2 in FRONTS:
			var spec := _spec(kind, front)
			assert_eq(ModernBuilder.check(spec), "", "%s facing %s" % [kind, front])
			var b := _build(spec)
			var mesh: MeshInstance3D = b.get_node("Mesh")
			var box := mesh.global_transform * mesh.get_aabb()
			# Awnings, roofs and fascias may reach a little over the pavement.
			var rect: Rect2 = spec.rect.grow(1.6)
			assert_true(rect.encloses(Rect2(box.position.x, box.position.z, box.size.x, box.size.z)), "%s facing %s stays on its plot: %s in %s" % [kind, front, box, spec.rect])
			assert_almost_eq(box.end.y, ModernBuilder.height_of(spec), 1.5, "%s stands its height" % kind)


func test_a_bad_spec_is_refused_with_what_is_wrong() -> void:
	var block := _spec(&"modern_block", Vector2(0, 1))
	block.floors = 12
	assert_string_contains(ModernBuilder.check(block), "12 floors")
	var low := _spec(&"office_tower", Vector2(0, 1))
	low.floors = 5
	assert_string_contains(ModernBuilder.check(low), "5 floors")
	low.floors = ModernBuilder.TOWER_MAX_FLOORS + 1
	assert_string_contains(ModernBuilder.check(low), "expected 9..20")
	var tiny := _spec(&"workshop", Vector2(0, 1))
	tiny.rect = Rect2(0, 0, 5, 5)
	assert_string_contains(ModernBuilder.check(tiny), "expected at least")
	var lost := _spec(&"motel", Vector2(0, 1))
	lost.erase("front")
	assert_string_contains(ModernBuilder.check(lost), "needs `front`")
	assert_null(ModernBuilder.build(lost))
	assert_push_error("needs `front`")


func test_the_block_gateway_leads_through_the_front_wing_into_the_courtyard() -> void:
	for front: Vector2 in FRONTS:
		var spec := _spec(&"modern_block", front)
		var b := _build(spec)
		var gate := ModernBuilder.gate_x(TownBuilder.row_size(spec))
		var depth := TownBuilder.row_size(spec).y
		for z: float in [depth / 2.0 - 1.0, depth / 2.0 - ModernBuilder.WING / 2.0, depth / 2.0 - ModernBuilder.WING + 1.0]:
			assert_false(_solid_at(b, b.to_global(Vector3(gate, 1.2, z))), "the passage is open at %.1f, front %s" % [z, front])
		assert_true(_solid_at(b, b.to_global(Vector3(gate + ModernBuilder.GATE.x, 1.2, depth / 2.0 - 1.0))), "the wing beside it is solid")
		assert_false(_solid_at(b, b.to_global(Vector3(0, 1.2, 0))), "the courtyard is open")


func test_people_can_stand_in_courtyards_yards_and_sheds_but_not_in_walls() -> void:
	var l := EstateLayout.new()
	l.size = Vector2(300, 300)
	var block := _spec(&"modern_block", Vector2(0, 1))
	var yard := _spec(&"scrapyard", Vector2(0, 1))
	yard.rect.position = Vector2(200, 100)
	l.buildings.append(block)
	l.buildings.append(yard)
	var court: Vector2 = (block.rect as Rect2).get_center()
	l.spawn = Vector3(court.x, 0, court.y)
	l.props.append({kind = &"bench", pos = court + Vector2(3, 0), rot = 0.0, seed = 1})
	l.places[&"fence"] = {pos = Vector3(yard.rect.get_center().x, 0, yard.rect.get_center().y), facing = 0.0}
	assert_eq(l.validate(), "")
	assert_false(l.is_walkable(block.rect.position + Vector2(3, 3)), "inside a wing")
	l.places[&"wall"] = {pos = Vector3(block.rect.position.x + 3, 0, block.rect.position.y + 3), facing = 0.0}
	assert_string_contains(l.validate(), "place 'wall'")


func test_a_layout_with_a_bad_modern_building_names_it() -> void:
	var l := EstateLayout.new()
	var block := _spec(&"modern_block", Vector2(0, 1))
	block.floors = 1
	l.buildings.append(block)
	assert_string_contains(l.validate(), "building 0: modern_block has 1 floors")


func test_the_workshop_roller_door_opens_wide_enough_for_a_car_and_shuts() -> void:
	var spec := _spec(&"workshop", Vector2(0, 1))
	var b := _build(spec)
	var size := TownBuilder.row_size(spec)
	var door_x := -size.x / 2.0 + 0.8 + ModernBuilder.ROLLER_DOOR.x / 2.0
	var front := size.y / 2.0 - 0.15
	assert_true(ModernBuilder.is_roller_door_open(b), "open for business")
	for x: float in [door_x - 1.0, door_x, door_x + 1.0]:
		assert_false(_solid_at(b, b.to_global(Vector3(x, 1.0, front))), "a car's width gets through at %.1f" % x)
	assert_false(_solid_at(b, b.to_global(Vector3(door_x, 1.0, 0.0))), "and the floor inside is clear")
	ModernBuilder.set_roller_door(b, false)
	assert_false(ModernBuilder.is_roller_door_open(b))
	assert_true(_solid_at(b, b.to_global(Vector3(door_x, 1.0, front))), "shut")
	assert_true(b.get_node("RollerDoor/Mesh").visible)


func test_the_motel_stairs_climb_to_the_walkway() -> void:
	var spec := _spec(&"motel", Vector2(0, 1))
	var b := _build(spec)
	var size := TownBuilder.row_size(spec)
	var stair_x := size.x / 2.0 - ModernBuilder.MOTEL_STAIR / 2.0
	var top := size.y / 2.0 - ModernBuilder.MOTEL_WALKWAY
	var bottom := top - ModernBuilder.MOTEL_STAIR_RUN
	assert_true(_solid_at(b, b.to_global(Vector3(stair_x, ModernBuilder.FLOOR - 0.15, top - 0.2))), "the stairs' top meets the walkway")
	assert_false(_solid_at(b, b.to_global(Vector3(stair_x, 0.6, bottom + 0.2))), "and their foot is at the ground")
	assert_true(_solid_at(b, b.to_global(Vector3(0, ModernBuilder.FLOOR - 0.1, size.y / 2.0 - 1.0))), "the walkway runs the length")


func test_the_skyline_stands_in_for_modern_buildings() -> void:
	var l := EstateLayout.new()
	l.size = Vector2(300, 300)
	l.buildings.append(_spec(&"modern_block", Vector2(0, 1)))
	var sky := Skyline.build(l)
	autofree(sky)
	var town: MeshInstance3D = sky.find_children("Town_*", "MeshInstance3D", false, false)[0]
	assert_almost_eq(town.get_aabb().end.y, ModernBuilder.height_of(l.buildings[0]), 0.01)


func test_a_tower_is_solid_all_the_way_up_and_its_people_stay_outside() -> void:
	var spec := _spec(&"office_tower", Vector2(0, 1))
	var b := _build(spec)
	var c: Vector2 = spec.rect.get_center()
	assert_true(_solid_at(b, Vector3(c.x, 2.0, c.y)), "solid at the street")
	assert_true(_solid_at(b, Vector3(c.x, ModernBuilder.height_of(spec) - ModernBuilder.TOWER_PLANT - 1.0, c.y)), "and under the roof")
	assert_eq(ModernBuilder.solid_rects(spec), [spec.rect] as Array[Rect2], "nobody walks inside")


func test_the_skyline_stands_in_for_towers() -> void:
	var l := EstateLayout.new()
	l.size = Vector2(300, 300)
	l.buildings.append(_spec(&"office_tower", Vector2(0, 1)))
	var sky := Skyline.build(l)
	autofree(sky)
	assert_almost_eq((sky.find_children("Town_*", "MeshInstance3D", false, false)[0] as MeshInstance3D).get_aabb().end.y, ModernBuilder.height_of(l.buildings[0]), 0.01)


func test_a_house_stands_back_behind_its_front_garden_with_a_gate_to_each_door() -> void:
	for kind: StringName in [&"house", &"semi_house"]:
		var spec := _spec(kind, Vector2(0, 1))
		var b := _build(spec)
		var r: Rect2 = spec.rect
		var garden_z := r.end.y - ModernBuilder.GARDEN_FRONT / 2.0
		assert_false(_solid_at(b, Vector3(r.get_center().x + 2.0, 0.5, garden_z)), "%s: open front garden" % kind)
		assert_true(_solid_at(b, Vector3(r.get_center().x, 1.0, r.end.y - ModernBuilder.GARDEN_FRONT - 2.0)), "%s: the house behind it" % kind)
		var size := TownBuilder.row_size(spec)
		var doors := 2 if kind == &"semi_house" else 1
		for u in doors:
			var gate_x: float = r.get_center().x + ModernBuilder._door_x(spec, size, u)
			assert_false(_solid_at(b, Vector3(gate_x, 0.5, r.end.y)), "%s: a gate in the front fence" % kind)
		assert_true(_solid_at(b, Vector3(r.position.x + 0.3, 0.5, r.end.y)), "%s: fence elsewhere along the front" % kind)
		assert_true(_solid_at(b, Vector3(r.position.x, 0.5, r.get_center().y)), "%s: and down the side" % kind)


func test_a_house_stand_in_is_the_house_not_its_plot() -> void:
	var l := EstateLayout.new()
	l.size = Vector2(300, 300)
	var spec := _spec(&"house", Vector2(0, 1))
	l.buildings.append(spec)
	var sky := Skyline.build(l)
	autofree(sky)
	var box := (sky.find_children("Town_*", "MeshInstance3D", false, false)[0] as MeshInstance3D).get_aabb()
	var house: Rect2 = ModernBuilder.solid_rects(spec)[0]
	assert_almost_eq(box.size.y, ModernBuilder.HOUSE_EAVES, 0.01, "to the eaves")
	assert_true(Rect2(box.position.x, box.position.z, box.size.x, box.size.z).is_equal_approx(house.grow(-Skyline.SINK)), "the house's footprint, garden left open")


func test_stand_ins_far_apart_are_separate_meshes() -> void:
	var l := EstateLayout.new()
	l.size = Vector2(800, 300)
	var near := _spec(&"office_tower", Vector2(0, 1))
	var far := near.duplicate()
	far.rect = Rect2(Vector2(600, 100), near.rect.size)
	l.buildings.append_array([near, far])
	var sky := Skyline.build(l)
	autofree(sky)
	assert_eq(sky.find_children("Town_*", "MeshInstance3D", false, false).size(), 2, "each fades by its own distance")
