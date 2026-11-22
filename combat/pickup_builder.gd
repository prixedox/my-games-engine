class_name PickupBuilder
extends RefCounted
## Builds the spinning pickups laid out in EstateLayout.pickups.

const COLORS := {&"bat": Color("8a6a42"), &"pistol": Color("2c2e30"), &"ammo": Color("c8a040"), &"armour": Color("3a5a8a")}


static func build(spec: Dictionary) -> Pickup:
	var p := Pickup.new()
	p.kind = spec.kind
	p.name = "Pickup_%s" % spec.kind
	p.position = Vector3(spec.pos.x, 0.0, spec.pos.y)
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = Pickup.RADIUS
	shape.shape = sphere
	shape.position.y = 0.9
	p.add_child(shape)
	var spinner := Node3D.new()
	spinner.name = "Spinner"
	spinner.position.y = 0.8
	p.add_child(spinner)
	var held := WeaponMeshes.held(spec.kind)
	if held:
		held.scale = Vector3.ONE * 2.0
		spinner.add_child(held)
	else:
		MeshKit.add_box(spinner, "Box", Vector3(0.35, 0.25, 0.25), Vector3(0, -0.12, 0), WeaponMeshes.emissive(COLORS[spec.kind]))
	return p
