extends GutTest
## Ids filed by world cell come back for a nearby spot without the far ones.


func test_near_returns_the_cells_round_a_spot_only() -> void:
	var idx := CellIndex.new()
	idx.add(Vector2(10, 10), 1)
	idx.add(Vector2(300, 10), 2)
	idx.add(Vector2(3000, 3000), 3)
	idx.add(Vector2(-20, 5), 4)
	var near := idx.near(Vector2(240, 10), 100.0)
	assert_true(1 in near, "same cell")
	assert_true(2 in near, "next cell, within reach")
	assert_false(3 in near, "kilometres away")
	assert_false(4 in near, "a cell further than the radius")


func test_an_id_is_filed_once_per_cell() -> void:
	var idx := CellIndex.new()
	idx.add(Vector2(10, 10), 5)
	idx.add(Vector2(20, 10), 5)
	assert_eq(idx.near(Vector2(10, 10), 1.0).size(), 1)
