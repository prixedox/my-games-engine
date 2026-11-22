class_name SetPieces
extends RefCounted
## One-off scenery a mission puts down and takes away again: things the city does not have
## every day, like a steelworks settling tank with barrels at its edge.

const TANK_SIZE := Vector3(14, 1.1, 9)
const WALL := 0.35
const WATER := Color(0.13, 0.15, 0.11)
const RUST := Color("6a3b22")
const DRUM := Color("2f4a6b")


## A concrete settling tank of dark, still water, centred on the node, with oil drums
## on its rim and one floating: where the Vlčí důl men sink what they do not want found.
static func sludge_tank() -> Node3D:
	var root := StaticBody3D.new()
	root.name = "SludgeTank"
	root.collision_layer = Layers.WORLD
	root.collision_mask = 0
	var concrete := TexCache.material(&"concrete", 5)
	var h := TANK_SIZE / 2.0
	for wall: Array in [
		[Vector3(TANK_SIZE.x, TANK_SIZE.y, WALL), Vector3(0, 0, -h.z)], [Vector3(TANK_SIZE.x, TANK_SIZE.y, WALL), Vector3(0, 0, h.z)],
		[Vector3(WALL, TANK_SIZE.y, TANK_SIZE.z), Vector3(-h.x, 0, 0)], [Vector3(WALL, TANK_SIZE.y, TANK_SIZE.z), Vector3(h.x, 0, 0)],
	]:
		MeshKit.add_box(root, "Wall", wall[0], wall[1], concrete)
		MeshKit.add_box_shape(root, wall[0], wall[1])
	var water := MeshInstance3D.new()
	water.name = "Water"
	var plane := PlaneMesh.new()
	plane.size = Vector2(TANK_SIZE.x - WALL, TANK_SIZE.z - WALL)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = WATER
	mat.roughness = 0.05
	mat.metallic = 0.6
	plane.material = mat
	water.mesh = plane
	water.position.y = TANK_SIZE.y * 0.75
	root.add_child(water)
	var drum := CylinderMesh.new()
	drum.top_radius = 0.3
	drum.bottom_radius = 0.3
	drum.height = 0.9
	drum.radial_segments = 10
	drum.material = MeshKit.flat(DRUM)
	var rusty := drum.duplicate() as CylinderMesh
	rusty.material = MeshKit.flat(RUST)
	for spot: Array in [[Vector3(-h.x - 0.6, 0.45, -1.2), drum], [Vector3(-h.x - 0.6, 0.45, -0.4), rusty], [Vector3(-h.x - 1.3, 0.45, -0.8), drum]]:
		MeshKit.add_mesh(root, "Drum", spot[1], spot[0])
	# One already in, lying on its side half under the water.
	var floating := MeshKit.add_mesh(root, "Sunk", rusty, Vector3(1.5, TANK_SIZE.y * 0.72, 1.0))
	floating.rotation = Vector3(PI / 2.0, 0.4, 0)
	return root
