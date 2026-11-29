extends GutTest
## A river through a town and out into the country: walled through the town, banked outside it,
## bridged where roads cross, and a car driven into it floods instead of driving along the bed.

const LEVEL := 1.0
const PAD_HEIGHT := 3.0
const WIDTH := 30.0
const RIVER_Z := 150.0


func _layout() -> EstateLayout:
	var l := EstateLayout.new()
	l.size = Vector2(512, 300)
	l.spawn = Vector3(20, 0, 20)
	# A town street crossing the river, and a country road crossing it further east.
	l.roads.append({from = Vector2(100, 10), to = Vector2(100, 290), width = 8.0})
	l.roads.append({from = Vector2(400, 10), to = Vector2(400, 290), width = 7.0, verge = &"grass"})
	var t := TerrainShape.new(2)
	t.add_pad(Rect2(0, 0, 220, 300), PAD_HEIGHT, 40.0)
	t.add_water(PackedVector2Array([Vector2(0, RIVER_Z), Vector2(250, RIVER_Z), Vector2(511, RIVER_Z + 20)]), WIDTH, LEVEL)
	t.grade(l.roads)
	l.terrain = t
	return l


func test_the_channel_is_carved_through_the_town_and_bridged() -> void:
	var l := _layout()
	assert_eq(l.validate(), "")
	var t := l.terrain
	assert_lt(t.height_at(Vector2(60, RIVER_Z)), LEVEL - 2.0, "the bed lies under the surface")
	assert_almost_eq(t.height_at(Vector2(60, RIVER_Z - WIDTH / 2.0 - 6.0)), PAD_HEIGHT, 0.001, "the town keeps its height to the wall")
	assert_eq(t.water_level_at(Vector2(60, RIVER_Z)), LEVEL)
	assert_true(is_nan(t.water_level_at(Vector2(60, 40))), "dry land has no water level")
	var on_bridge := Vector2(100, RIVER_Z)
	assert_lt(t.height_at(on_bridge), LEVEL, "the channel runs on open under the bridge")
	assert_almost_eq(l.height_at(on_bridge), PAD_HEIGHT, 0.05, "the deck carries the street at the town's height")
	var walk := WalkGraph.from_layout(l)
	var pavement := Vector2(100 + 4.0 + GroundBuilder.PAVEMENT_WIDTH / 2.0, RIVER_Z)
	assert_almost_eq(walk.height_at(pavement), l.height_at(pavement), 0.001, "walkers cross on the deck")
	assert_gt(LaneGraph.from_layout(l).height_at(Vector2(398, RIVER_Z + 17)), LEVEL, "cars cross the country bridge above the water")


func test_the_built_river_has_walls_in_town_decks_and_a_solid_bridge() -> void:
	var l := _layout()
	var world := WorldBuilder.build(l)
	add_child_autofree(world)
	var water := world.get_node("Water/Water0")
	assert_not_null(water.get_node("Surface"))
	var normals: PackedVector3Array = water.get_node("Surface").mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
	assert_true(Array(normals).all(func(n: Vector3) -> bool: return n.y > 0.99), "the surface faces up, so it is not culled from above")
	var walls: StaticBody3D = water.get_node("Walls")
	for shape: CollisionShape3D in walls.get_children().filter(func(n: Node) -> bool: return n is CollisionShape3D):
		assert_lt(shape.position.x, 230.0, "walls only where the river runs through the town")
	assert_not_null(water.get_node("Bridges"))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := world.get_world_3d().direct_space_state
	var deck := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(100, 20, RIVER_Z), Vector3(100, -20, RIVER_Z), Layers.WORLD))
	assert_false(deck.is_empty())
	assert_almost_eq(deck.position.y, PAD_HEIGHT, 0.1, "a car finds the deck under it on the bridge")
	var bed := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(60, 20, RIVER_Z), Vector3(60, -20, RIVER_Z), Layers.WORLD))
	assert_lt(bed.position.y, LEVEL - 2.0, "off the bridge the river is open to its bed")


func test_a_car_driven_into_the_river_floods_and_stops() -> void:
	var l := _layout()
	var world := WorldBuilder.build(l)
	add_child_autofree(world)
	var car := CarBuilder.build(&"hranatka", 1)
	world.add_child(car)
	car.global_position = Vector3(300, LEVEL + 2.0, RIVER_Z + 10.0)
	car.occupied = true
	await wait_seconds(2.0)
	assert_true(car.flooded, "in the water")
	var from := car.global_position
	car.set_controls(1.0, 0.0, 0.0, false)
	await wait_seconds(3.0)
	assert_lt(car.global_position.distance_to(from), 2.0, "the drowned engine drives nowhere")
	assert_lt(car.global_position.y, LEVEL, "it settles in the water")


func test_validate_catches_a_water_off_the_estate() -> void:
	var l := EstateLayout.new()
	l.size = Vector2(200, 200)
	l.spawn = Vector3(10, 0, 10)
	var t := TerrainShape.new(1)
	t.add_water(PackedVector2Array([Vector2(50, 50), Vector2(250, 50)]), 20.0, 0.0)
	t.grade([] as Array[Dictionary])
	l.terrain = t
	assert_string_contains(l.validate(), "water 0 point (250.0, 50.0) is off the estate")
