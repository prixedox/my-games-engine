class_name WaterArea
extends Area3D
## The volume of one water, surface at `level`: a car driven into it floods (Car.flood), its engine
## dead, and settles on the bed instead of driving along it.

var level := 0.0


func _init() -> void:
	collision_layer = 0
	collision_mask = Layers.VEHICLES
	monitorable = false
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if body is Car:
		(body as Car).flood()
