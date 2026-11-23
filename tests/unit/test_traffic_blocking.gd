extends GutTest


func _driven(blocked_by: Object = null) -> Car:
	var car := CarBuilder.build(&"lidovka", 1)
	autofree(car)
	var d := TrafficDriver.new()
	d.name = "TrafficDriver"
	d.car = car
	d.blocked_by = blocked_by
	car.add_child(d)
	return car


func _driver(car: Car) -> TrafficDriver:
	return car.get_node("TrafficDriver")


func test_finds_a_loop_of_cars_waiting_on_each_other() -> void:
	var a := _driven()
	var b := _driven(a)
	_driver(a).blocked_by = b
	assert_eq(_driver(a)._blocking_loop(), [b] as Array[Car])


## Another driver's blocked_by is from its last frame and can name a car freed since.
func test_a_chain_through_a_freed_car_is_no_loop() -> void:
	var gone := CarBuilder.build(&"lidovka", 1)
	var b := _driven(gone)
	var a := _driven(b)
	gone.free()
	assert_eq(_driver(a)._blocking_loop(), [] as Array[Car])
