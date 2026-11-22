class_name Fire
extends Node3D
## A burning patch the size of `size`: rising flames, a column of smoke, and a
## flickering orange light that throws the surroundings into moving shadow.

const FLAME := Color(1.0, 0.55, 0.15)
const SMOKE := Color(0.12, 0.11, 0.1, 0.55)
const LIGHT_ENERGY := 3.0
const FLICKER_HZ := 9.0

var size := Vector3(4, 2, 1)

var _light := OmniLight3D.new()
var _t := 0.0

static var _flame_mat: StandardMaterial3D
static var _smoke_mat: StandardMaterial3D
static var _puff: ImageTexture


## A fire across a `burning_size` box (width, flame height, depth), centred on the node.
static func make(burning_size: Vector3) -> Fire:
	var f := Fire.new()
	f.name = "Fire"
	f.size = burning_size
	return f


func _ready() -> void:
	var flames := _particles(_flames(), 240, 1.0, Vector3(0, 4.2, 0), 0.8)
	(flames.process_material as ParticleProcessMaterial).color_ramp = _ramp([Color(1, 0.9, 0.5, 0.9), Color(1, 0.5, 0.1, 0.8), Color(0.7, 0.15, 0.05, 0.0)])
	(flames.process_material as ParticleProcessMaterial).scale_curve = _shrink()
	add_child(flames)
	var smoke := _particles(_smoke(), 60, 4.5, Vector3(0, 2.2, 0), 2.2)
	(smoke.process_material as ParticleProcessMaterial).color_ramp = _ramp([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.6), Color(1, 1, 1, 0.0)])
	add_child(smoke)
	_light.light_color = FLAME
	_light.omni_range = maxf(size.x, size.z) * 2.5 + 6.0
	_light.position.y = size.y * 0.7
	add_child(_light)


func _process(delta: float) -> void:
	_t += delta
	# Two detuned waves flicker without a noise texture.
	var f := 0.75 + 0.15 * sin(_t * FLICKER_HZ) + 0.1 * sin(_t * FLICKER_HZ * 2.3 + 1.7)
	_light.light_energy = LIGHT_ENERGY * f


func _particles(mat: Material, count: int, life: float, velocity: Vector3, quad: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = count
	p.lifetime = life
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-size.x, -1, -size.z), Vector3(size.x * 2, 20, size.z * 2))
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(size.x / 2.0, 0.2, size.z / 2.0)
	process.direction = Vector3.UP
	process.spread = 12.0
	process.initial_velocity_min = velocity.y * 0.6
	process.initial_velocity_max = velocity.y
	process.gravity = Vector3(0.4, 0, 0)
	process.scale_min = 0.7
	process.scale_max = 1.4
	process.damping_min = 0.5
	process.damping_max = 1.0
	p.process_material = process
	var mesh := QuadMesh.new()
	mesh.size = Vector2(quad, quad)
	mesh.material = mat
	p.draw_pass_1 = mesh
	return p


## A soft round puff, white in the middle and clear at the edge, so sprites have no corners.
static func _soft() -> ImageTexture:
	if _puff == null:
		var n := 64
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var r := Vector2(x - n / 2.0 + 0.5, y - n / 2.0 + 0.5).length() / (n / 2.0)
				img.set_pixel(x, y, Color(1, 1, 1, pow(clampf(1.0 - r, 0.0, 1.0), 1.6)))
		img.generate_mipmaps()
		_puff = ImageTexture.create_from_image(img)
	return _puff


static func _ramp(colors: Array[Color]) -> GradientTexture1D:
	var g := Gradient.new()
	g.colors = PackedColorArray(colors)
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	var tex := GradientTexture1D.new()
	tex.gradient = g
	return tex


static func _shrink() -> CurveTexture:
	var c := Curve.new()
	c.add_point(Vector2(0, 1))
	c.add_point(Vector2(1, 0.2))
	var tex := CurveTexture.new()
	tex.curve = c
	return tex


static func _flames() -> StandardMaterial3D:
	if _flame_mat == null:
		_flame_mat = StandardMaterial3D.new()
		_flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flame_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_flame_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_flame_mat.albedo_texture = _soft()
		_flame_mat.vertex_color_use_as_albedo = true
		_flame_mat.albedo_color = Color(1.6, 1.4, 1.2)
	return _flame_mat


static func _smoke() -> StandardMaterial3D:
	if _smoke_mat == null:
		_smoke_mat = StandardMaterial3D.new()
		_smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_smoke_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_smoke_mat.albedo_texture = _soft()
		_smoke_mat.vertex_color_use_as_albedo = true
		_smoke_mat.albedo_color = SMOKE
	return _smoke_mat
