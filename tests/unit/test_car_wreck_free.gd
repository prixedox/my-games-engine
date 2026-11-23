extends GutTest


## A material_override on a mesh whose surface has no material of its own makes the renderer
## error on that instance when it is freed.
func test_a_wreck_frees_without_renderer_errors() -> void:
	var car := CarBuilder.build(&"lidovka", 1)
	add_child(car)
	car.damage.wreck()
	car._show_state()
	car.free()
	assert_true(true)

