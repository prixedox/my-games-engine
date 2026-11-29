extends GutTest
## A country road has grass verges: no kerbs, no pavements, nobody walking along it.


func _layout(verge: StringName) -> EstateLayout:
	var l := EstateLayout.new()
	l.size = Vector2(300, 60)
	l.spawn = Vector3(5, 0, 5)
	l.roads.append({from = Vector2(0, 30), to = Vector2(300, 30), width = 7.0, verge = verge})
	return l


func test_a_grass_verge_drops_the_pavements_and_the_walk_along_them() -> void:
	var l := _layout(&"grass")
	assert_eq(l.validate(), "")
	assert_eq(GroundBuilder.pavement_rects(l, 0).size(), 0)
	assert_eq(WalkGraph.from_layout(l).points.size(), 0, "nobody walks a country road")
	var ground := GroundBuilder.build(l)
	autofree(ground)
	assert_null(ground.get_node_or_null("Pavement0_0"))
	assert_eq(GroundDetail.surface_height(l, Vector2(100, 30 + 3.5 + 1.0)), 0.0, "the verge is lawn, not kerb")
	assert_eq(GroundBuilder.footing(l, Vector3(100, 0, 30 + 3.5 + 1.0)), &"grass")
	var town := _layout(&"pavement")
	assert_eq(GroundBuilder.pavement_rects(town, 0).size(), 2, "a town road keeps its pavements")


func test_an_unknown_verge_is_refused() -> void:
	assert_string_contains(_layout(&"moat").validate(), "unknown verge 'moat'")
