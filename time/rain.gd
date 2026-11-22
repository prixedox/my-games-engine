class_name Rain
extends GPUParticles3D
## Falling rain streaks in a box around the camera, as dense as the weather says.

const BOX := Vector3(40.0, 18.0, 40.0)
const DROPS := 3000
const FALL_SPEED := 16.0
## Below this the sky only drizzles too little to draw.
const MIN_RAIN := 0.02

var _weather: Weather


func setup(weather: Weather) -> void:
	_weather = weather
	name = "Rain"
	amount = DROPS
	lifetime = BOX.y / FALL_SPEED
	# Drops keep falling where they were spawned while the box follows the camera.
	local_coords = false
	visibility_aabb = AABB(-BOX, BOX * 2.0)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(BOX.x / 2.0, 0.5, BOX.z / 2.0)
	process.direction = Vector3(0.12, -1.0, 0.05)
	process.spread = 2.0
	process.initial_velocity_min = FALL_SPEED * 0.9
	process.initial_velocity_max = FALL_SPEED * 1.1
	process.gravity = Vector3.ZERO
	process_material = process
	var streak := QuadMesh.new()
	streak.size = Vector2(0.012, 0.55)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.75, 0.8, 0.88, 0.35)
	# Streaks stay upright and turn to face the camera around their own axis.
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	mat.billboard_keep_scale = true
	streak.material = mat
	draw_pass_1 = streak
	emitting = false
	_update()


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		global_position = cam.global_position + Vector3(0, BOX.y / 2.0, 0)
	_update()


func _update() -> void:
	emitting = _weather.rain > MIN_RAIN
	amount_ratio = _weather.rain
