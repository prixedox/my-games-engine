class_name ImpactFx
extends RefCounted
## One-shot effects where a shot lands or leaves the barrel: blood on people, sparks on
## cars, dust and a bullet hole on everything else (each with its tick of sound), and a
## muzzle flash with a light pop.

enum Kind { BLOOD, SPARKS, DUST }

const LIFETIME := 0.6
const MUZZLE_S := 0.06
## Oldest bullet holes vanish first, so a long firefight cannot pile up decals.
const MAX_HOLES := 48
const HOLE_SIZE := 0.12

const SOUNDS := {Kind.BLOOD: &"impact_flesh", Kind.SPARKS: &"impact_metal", Kind.DUST: &"impact_dust"}
const LOOKS := {
	Kind.BLOOD: {color = Color("7a0e0e"), count = 22, speed = 2.6, gravity = 9.8, size = 0.08, glow = false},
	Kind.SPARKS: {color = Color("ffd27a"), count = 24, speed = 7.0, gravity = 9.8, size = 0.04, glow = true},
	Kind.DUST: {color = Color(0.66, 0.63, 0.58, 0.75), count = 10, speed = 1.3, gravity = 1.0, size = 0.2, glow = false},
}

static var _materials: Dictionary = {}
static var _holes: Array[Decal] = []
static var _hole_texture: ImageTexture
static var _flash_mesh: Mesh


## What a bullet hitting `target` (null for the world) throws up.
static func kind_for(target: Node3D) -> Kind:
	if target is Car:
		return Kind.SPARKS
	if target != null and target.has_method("take_damage"):
		return Kind.BLOOD
	return Kind.DUST


## Spray at `point` along `normal`, plus a bullet hole when the world was hit.
static func hit(parent: Node, point: Vector3, normal: Vector3, target: Node3D) -> GPUParticles3D:
	var kind := kind_for(target)
	var spray := _spray(kind, normal)
	parent.add_child(spray)
	spray.global_position = point
	spray.emitting = true
	Sfx.at(SOUNDS[kind], point)
	# A timer, not `finished`: GPU particles never report finishing without a real renderer.
	parent.get_tree().create_timer(LIFETIME + 0.2, false, true).timeout.connect(spray.queue_free)
	if kind == Kind.DUST and normal != Vector3.ZERO:
		_add_hole(parent, point, normal)
	return spray


## A star of light at the muzzle and a short light pop that lights the shooter's surroundings.
static func muzzle(parent: Node, at: Vector3, dir: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "MuzzleFlash"
	parent.add_child(root)
	root.global_position = at
	if dir.length() > 0.001:
		root.look_at(at + dir, Vector3.UP if absf(dir.normalized().y) < 0.99 else Vector3.RIGHT)
	var star := MeshInstance3D.new()
	star.mesh = _flash()
	star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	star.rotation.z = randf() * TAU
	root.add_child(star)
	var light := OmniLight3D.new()
	light.light_color = Color("ffc070")
	light.light_energy = 2.0
	light.omni_range = 5.0
	root.add_child(light)
	parent.get_tree().create_timer(MUZZLE_S, false, true).timeout.connect(root.queue_free)
	return root


static func _spray(kind: Kind, normal: Vector3) -> GPUParticles3D:
	var look: Dictionary = LOOKS[kind]
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = look.count
	p.lifetime = LIFETIME
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var process := ParticleProcessMaterial.new()
	process.direction = normal if normal != Vector3.ZERO else Vector3.UP
	process.spread = 35.0
	process.initial_velocity_min = look.speed * 0.5
	process.initial_velocity_max = look.speed
	process.gravity = Vector3(0, -look.gravity, 0)
	process.scale_min = 0.6
	process.scale_max = 1.2
	p.process_material = process
	var quad := QuadMesh.new()
	quad.size = Vector2(look.size, look.size)
	quad.material = _material(kind)
	p.draw_pass_1 = quad
	return p


static func _material(kind: Kind) -> StandardMaterial3D:
	if not _materials.has(kind):
		var look: Dictionary = LOOKS[kind]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = look.color
		if look.color.a < 1.0:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if look.glow else BaseMaterial3D.SHADING_MODE_PER_PIXEL
		if look.glow:
			mat.emission_enabled = true
			mat.emission = look.color
			mat.emission_energy_multiplier = 4.0
		_materials[kind] = mat
	return _materials[kind]


static func _flash() -> Mesh:
	if _flash_mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		# Two crossed diamonds along the barrel and one facing it read as a flash from any side.
		for basis: Basis in [Basis.IDENTITY, Basis(Vector3.FORWARD, PI / 2.0)]:
			for v: Vector3 in [Vector3(0, 0.07, 0), Vector3(0, 0, -0.35), Vector3(0, -0.07, 0), Vector3(0, 0.07, 0), Vector3(0, -0.07, 0), Vector3(0, 0, 0.05)]:
				st.add_vertex(basis * v)
		for v: Vector3 in [Vector3(0.12, 0, 0), Vector3(0, 0.12, 0), Vector3(-0.12, 0, 0), Vector3(0.12, 0, 0), Vector3(-0.12, 0, 0), Vector3(0, -0.12, 0)]:
			st.add_vertex(v + Vector3(0, 0, -0.04))
		_flash_mesh = st.commit()
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.albedo_color = Color("ffe0a0")
		mat.emission_enabled = true
		mat.emission = Color("ffb050")
		mat.emission_energy_multiplier = 6.0
		_flash_mesh.surface_set_material(0, mat)
	return _flash_mesh


static func _add_hole(parent: Node, point: Vector3, normal: Vector3) -> void:
	_holes.assign(_holes.filter(func(d: Variant) -> bool: return is_instance_valid(d)))
	if _holes.size() >= MAX_HOLES:
		_holes.pop_front().queue_free()
	var decal := Decal.new()
	decal.texture_albedo = _hole()
	decal.size = Vector3(HOLE_SIZE, 0.1, HOLE_SIZE)
	decal.cull_mask = 1
	parent.add_child(decal)
	decal.global_position = point
	# A decal projects along its local -Y, so -Y must point into the surface.
	var up := normal.normalized()
	var side := up.cross(Vector3.UP if absf(up.y) < 0.99 else Vector3.RIGHT).normalized()
	decal.global_basis = Basis(side, up, side.cross(up)).rotated(up, randf() * TAU)
	_holes.append(decal)


static func _hole() -> ImageTexture:
	if _hole_texture == null:
		var size := 32
		var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
		for y in size:
			for x in size:
				var r := Vector2(x - size / 2.0 + 0.5, y - size / 2.0 + 0.5).length() / (size / 2.0)
				# Dark core, a lighter chipped ring, then nothing.
				var core := 1.0 - smoothstep(0.18, 0.3, r)
				var ring := (1.0 - smoothstep(0.55, 0.95, r)) * 0.45
				img.set_pixel(x, y, Color(0.08, 0.07, 0.06, maxf(core, ring)))
		_hole_texture = ImageTexture.create_from_image(img)
	return _hole_texture
