class_name WeaponMeshes
extends RefCounted
## Held weapons and shot effects, built from boxes like everything else.

const WOOD := Color("8a6a42")
const DARK_WOOD := Color("5a3a22")
const STEEL := Color("2c2e30")
const BLUED := Color("1c1e22")
const TRACER := Color("fff0c0")
const BLADE := Color("b8bcc0")
const BOTTLE := Color("2f5a2a")
const RAG := Color("c9b98a")
const OLIVE := Color("4a5232")


## The mesh held in the right hand for `id` (null for fists). Hand origin, barrel along -Z.
static func held(id: StringName) -> Node3D:
	id = WeaponSpecs.look_of(id)
	if not id in [&"knife", &"bat", &"crowbar", &"pistol", &"sokol", &"shotgun", &"vosa", &"samopal", &"bolt_rifle", &"molotov", &"grenade"]:
		return null
	var root := Node3D.new()
	root.name = "Held_%s" % id
	match id:
		&"knife":
			MeshKit.add_box(root, "Handle", Vector3(0.025, 0.03, 0.1), Vector3(0, 0, 0), MeshKit.flat(DARK_WOOD))
			MeshKit.add_box(root, "Barrel", Vector3(0.006, 0.025, 0.14), Vector3(0, 0.003, -0.12), MeshKit.flat(BLADE))
		&"bat":
			MeshKit.add_box(root, "Handle", Vector3(0.04, 0.04, 0.3), Vector3(0, -0.02, -0.1), MeshKit.flat(WOOD))
			MeshKit.add_box(root, "Barrel", Vector3(0.07, 0.07, 0.55), Vector3(0, -0.035, -0.5), MeshKit.flat(WOOD))
		&"crowbar":
			var bar := MeshKit.flat(Color("3a3f44"))
			MeshKit.add_box(root, "Barrel", Vector3(0.025, 0.025, 0.7), Vector3(0, -0.012, -0.3), bar)
			var claw := MeshKit.add_box(root, "Claw", Vector3(0.03, 0.025, 0.1), Vector3(0, 0.0, -0.66), bar)
			claw.rotation.x = 0.9
			MeshKit.add_box(root, "Tip", Vector3(0.035, 0.02, 0.06), Vector3(0, -0.012, 0.07), MeshKit.flat(Color("8a2a22")))
		&"sokol":
			MeshKit.add_box(root, "Grip", Vector3(0.038, 0.115, 0.055), Vector3(0, -0.095, 0.005), MeshKit.flat(Color("3a2a22")))
			MeshKit.add_box(root, "Slide", Vector3(0.036, 0.045, 0.21), Vector3(0, 0.0, -0.08), MeshKit.flat(BLUED))
			MeshKit.add_box(root, "Guard", Vector3(0.01, 0.025, 0.05), Vector3(0, -0.035, -0.04), MeshKit.flat(BLUED))
		&"bolt_rifle":
			_bolt_rifle(root)
		&"pistol":
			MeshKit.add_box(root, "Grip", Vector3(0.035, 0.11, 0.05), Vector3(0, -0.09, 0), MeshKit.flat(STEEL))
			MeshKit.add_box(root, "Slide", Vector3(0.035, 0.04, 0.19), Vector3(0, 0.0, -0.07), MeshKit.flat(STEEL))
		&"shotgun":
			_sawn_off(root)
		&"vosa":
			_vosa(root)
		&"samopal":
			_samopal(root)
		&"molotov":
			MeshKit.add_box(root, "Bottle", Vector3(0.07, 0.07, 0.2), Vector3(0, 0, -0.05), MeshKit.flat(BOTTLE))
			MeshKit.add_box(root, "Neck", Vector3(0.03, 0.03, 0.08), Vector3(0, 0, -0.19), MeshKit.flat(BOTTLE))
			MeshKit.add_box(root, "Rag", Vector3(0.035, 0.035, 0.06), Vector3(0, 0.01, -0.25), MeshKit.flat(RAG))
		&"grenade":
			MeshKit.add_box(root, "Body", Vector3(0.065, 0.08, 0.065), Vector3(0, 0, -0.03), MeshKit.flat(OLIVE))
			MeshKit.add_box(root, "Fuse", Vector3(0.025, 0.035, 0.025), Vector3(0, 0.055, -0.03), MeshKit.flat(STEEL))
			MeshKit.add_box(root, "Lever", Vector3(0.012, 0.07, 0.015), Vector3(0.03, 0.02, -0.03), MeshKit.flat(STEEL))
	return root


## Two barrels side by side cut short, a wooden fore-end under them, a steel action and
## a stock sawn down to a pistol grip.
static func _sawn_off(root: Node3D) -> void:
	var wood := MeshKit.flat(DARK_WOOD)
	var steel := MeshKit.flat(BLUED)
	MeshKit.add_box(root, "Grip", Vector3(0.038, 0.12, 0.055), Vector3(0, -0.075, 0.035), wood)
	MeshKit.add_box(root, "Wrist", Vector3(0.04, 0.045, 0.1), Vector3(0, -0.01, 0.02), wood)
	MeshKit.add_box(root, "Action", Vector3(0.05, 0.055, 0.09), Vector3(0, 0.01, -0.07), steel)
	MeshKit.add_box(root, "Guard", Vector3(0.012, 0.03, 0.06), Vector3(0, -0.025, -0.02), steel)
	for side: float in [-1.0, 1.0]:
		MeshKit.add_mesh(root, "BarrelL" if side < 0.0 else "BarrelR", _tube(0.012, 0.32), Vector3(side * 0.0125, 0.022, -0.27))
	MeshKit.add_box(root, "Rib", Vector3(0.008, 0.008, 0.31), Vector3(0, 0.036, -0.27), steel)
	MeshKit.add_box(root, "ForeEnd", Vector3(0.042, 0.03, 0.15), Vector3(0, -0.003, -0.19), wood)


## A boxy machine pistol: a long magazine ahead of the trigger, a short shroud and
## barrel, and a wire stock folded over the top.
static func _vosa(root: Node3D) -> void:
	var steel := MeshKit.flat(STEEL)
	var black := MeshKit.flat(BLUED)
	MeshKit.add_box(root, "Grip", Vector3(0.032, 0.1, 0.045), Vector3(0, -0.075, 0.01), MeshKit.flat(Color("3a2a22")))
	MeshKit.add_box(root, "Receiver", Vector3(0.036, 0.05, 0.2), Vector3(0, -0.005, -0.06), steel)
	MeshKit.add_box(root, "Magazine", Vector3(0.022, 0.15, 0.03), Vector3(0, -0.095, -0.07), black)
	MeshKit.add_box(root, "Guard", Vector3(0.01, 0.025, 0.055), Vector3(0, -0.04, -0.025), black)
	MeshKit.add_mesh(root, "Barrel", _tube(0.007, 0.06), Vector3(0, 0.0, -0.19))
	MeshKit.add_box(root, "Stock", Vector3(0.03, 0.008, 0.18), Vector3(0, 0.024, -0.03), black)
	MeshKit.add_box(root, "Sight", Vector3(0.01, 0.012, 0.012), Vector3(0, 0.028, -0.15), black)


## A rifle in the old army pattern: wooden butt and fore-end, a pressed-steel receiver,
## a curved magazine (two boxes canted forward) and a long barrel with a front sight.
static func _samopal(root: Node3D) -> void:
	var wood := MeshKit.flat(WOOD)
	var steel := MeshKit.flat(STEEL)
	var black := MeshKit.flat(BLUED)
	MeshKit.add_box(root, "Grip", Vector3(0.032, 0.1, 0.045), Vector3(0, -0.07, 0.02), wood)
	MeshKit.add_box(root, "Stock", Vector3(0.04, 0.09, 0.28), Vector3(0, -0.03, 0.2), wood)
	MeshKit.add_box(root, "Receiver", Vector3(0.042, 0.06, 0.26), Vector3(0, 0.0, -0.09), steel)
	MeshKit.add_box(root, "Magazine", Vector3(0.026, 0.11, 0.04), Vector3(0, -0.08, -0.1), black)
	var lower := MeshKit.add_box(root, "MagazineCurve", Vector3(0.026, 0.09, 0.04), Vector3(0, -0.16, -0.125), black)
	lower.rotation.x = -0.35
	MeshKit.add_box(root, "ForeEnd", Vector3(0.046, 0.045, 0.2), Vector3(0, -0.005, -0.3), wood)
	MeshKit.add_mesh(root, "Barrel", _tube(0.009, 0.34), Vector3(0, 0.012, -0.47))
	MeshKit.add_box(root, "Sight", Vector3(0.01, 0.03, 0.012), Vector3(0, 0.035, -0.6), black)
	MeshKit.add_box(root, "Guard", Vector3(0.01, 0.025, 0.05), Vector3(0, -0.04, -0.02), black)


## A long bolt-action rifle: one wooden stock from butt to fore-end, a round receiver,
## the bolt handle sticking out to the right and a long barrel past the wood.
static func _bolt_rifle(root: Node3D) -> void:
	var wood := MeshKit.flat(DARK_WOOD)
	var steel := MeshKit.flat(BLUED)
	MeshKit.add_box(root, "Stock", Vector3(0.04, 0.1, 0.3), Vector3(0, -0.06, 0.2), wood)
	MeshKit.add_box(root, "Grip", Vector3(0.035, 0.07, 0.08), Vector3(0, -0.05, 0.02), wood)
	MeshKit.add_box(root, "ForeEnd", Vector3(0.044, 0.045, 0.5), Vector3(0, -0.03, -0.27), wood)
	MeshKit.add_box(root, "Receiver", Vector3(0.034, 0.035, 0.14), Vector3(0, 0.012, -0.04), steel)
	MeshKit.add_box(root, "Bolt", Vector3(0.06, 0.012, 0.012), Vector3(0.03, 0.02, 0.02), steel)
	MeshKit.add_mesh(root, "Barrel", _tube(0.009, 0.42), Vector3(0, 0.018, -0.52))
	MeshKit.add_box(root, "Sight", Vector3(0.008, 0.025, 0.01), Vector3(0, 0.035, -0.72), steel)
	MeshKit.add_box(root, "Guard", Vector3(0.01, 0.025, 0.05), Vector3(0, -0.05, -0.04), steel)


## A barrel: an open eight-sided tube along Z, its bore dark.
static func _tube(radius: float, length: float) -> Mesh:
	var m := CylinderMesh.new()
	m.top_radius = radius
	m.bottom_radius = radius
	m.height = length
	m.radial_segments = 8
	m.rings = 1
	m.material = MeshKit.flat(BLUED)
	var turned := ArrayMesh.new()
	var arrays := m.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	# Cylinders stand along Y; lay this one along -Z like every barrel here.
	var turn := Basis(Vector3.RIGHT, PI / 2.0)
	for i in verts.size():
		verts[i] = turn * verts[i]
		normals[i] = turn * normals[i]
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = null
	turned.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	turned.surface_set_material(0, MeshKit.flat(BLUED))
	return turned


static func emissive(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 3.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat


## A thin bright box stretched from `from` to `to`, freed after `seconds`.
static func tracer(parent: Node, from: Vector3, to: Vector3, seconds: float) -> void:
	var length := from.distance_to(to)
	if length < 0.05:
		return
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.02, 0.02, length)
	box.material = emissive(TRACER)
	mi.mesh = box
	parent.add_child(mi)
	mi.look_at_from_position((from + to) / 2.0, to, Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.RIGHT)
	parent.get_tree().create_timer(seconds, false, true).timeout.connect(mi.queue_free)
