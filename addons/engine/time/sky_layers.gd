class_name SkyLayers
extends Node3D
## Drifting clouds and a night starfield, drawn as camera-following meshes instead of in
## the sky shader: a sky shader that animates refreshes the sky's lighting every frame,
## which costs integrated GPUs about 8 ms.

const CLOUD_HEIGHT := 380.0
const CLOUD_SIZE := 6000.0
const STAR_RADIUS := 3000.0
## Metres per second the cloud pattern drifts.
const WIND := Vector2(4.0, 1.5)
const CLOUD_DAY := Color("f6f2ea")
const CLOUD_SHADE_DAY := Color("aeb6c4")
const CLOUD_NIGHT := Color("2a3248")
const CLOUD_SHADE_NIGHT := Color("161b28")
const CLOUD_GREY := Color("a3a8b0")
const CLOUD_SHADE_GREY := Color("666b74")
## Noise threshold for cloud: high leaves scattered fair-weather clouds, low closes the sky.
const COVERAGE_CLEAR := 0.48
const COVERAGE_OVERCAST := 0.18

const CLOUD_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec3 lit_color : source_color;
uniform vec3 shade_color : source_color;
uniform vec3 glow_color : source_color;
uniform float glow = 0.0;
uniform vec2 wind = vec2(0.0);
uniform float coverage = 0.48;
varying vec3 world_pos;
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 uv = (world_pos.xz + wind * TIME) / 2600.0;
	float n = texture(noise, uv).r * 0.62 + texture(noise, uv * 3.1 + vec2(0.37, 0.11)).r * 0.38;
	float body = smoothstep(coverage, coverage + 0.22, n);
	float dist = length(world_pos.xz - CAMERA_POSITION_WORLD.xz);
	// Thin out towards the horizon so the plane's edge never shows.
	float fade = 1.0 - smoothstep(900.0, 2700.0, dist);
	// Thick cloud cores are darker underneath; the rims catch the light.
	vec3 col = mix(lit_color, shade_color, smoothstep(coverage + 0.1, coverage + 0.45, n));
	col = mix(col, glow_color, glow * (1.0 - body * 0.5));
	ALBEDO = col;
	ALPHA = body * fade * 0.92;
}
"""

const STAR_SHADER := """
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, fog_disabled, shadows_disabled, blend_add;
uniform float night = 0.0;
varying vec3 dir;
float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
void vertex() {
	dir = VERTEX;
}
void fragment() {
	vec3 d = normalize(dir);
	// Stereographic grid over the upper dome, one candidate star per cell.
	vec2 p = d.xz / (d.y + 1.0) * 260.0;
	vec2 cell = floor(p);
	float h = hash(cell);
	vec2 offset = vec2(hash(cell + 1.7), hash(cell + 9.3)) - 0.5;
	float r = length(fract(p) - 0.5 - offset * 0.6);
	float twinkle = 0.75 + 0.25 * sin(TIME * (1.0 + h * 3.0) + h * 40.0);
	float star = step(0.975, h) * smoothstep(0.09, 0.0, r) * twinkle;
	// Haze swallows stars near the horizon.
	star *= smoothstep(0.05, 0.35, d.y);
	ALBEDO = vec3(0.85, 0.9, 1.0) * star * night * (0.5 + 0.5 * h);
}
"""

var _clock: GameClock
var _sun: DirectionalLight3D
var _weather: Weather
var _clouds: MeshInstance3D
var _stars: MeshInstance3D
var _cloud_mat: ShaderMaterial
var _star_mat: ShaderMaterial


func setup(clock: GameClock, sun: DirectionalLight3D, weather: Weather) -> void:
	_clock = clock
	_sun = sun
	_weather = weather
	_clouds = _layer("Clouds", _cloud_mesh(), CLOUD_SHADER)
	_cloud_mat = _clouds.material_override
	_cloud_mat.set_shader_parameter("noise", _cloud_noise())
	_cloud_mat.set_shader_parameter("wind", WIND)
	_stars = _layer("Stars", _star_mesh(), STAR_SHADER)
	_star_mat = _stars.material_override
	_update_colours()


## Cloud look for the current time and weather: white by day, sun-tinted at dusk, dark
## blue at night, grey and closed when overcast.
func cloud_colours() -> Dictionary:
	var night := _clock.night_factor()
	var grey := _weather.overcast
	return {
		lit = CLOUD_DAY.lerp(CLOUD_GREY, grey).lerp(CLOUD_NIGHT, night),
		shade = CLOUD_SHADE_DAY.lerp(CLOUD_SHADE_GREY, grey).lerp(CLOUD_SHADE_NIGHT, night),
		glow = _clock.dusk_factor() * (1.0 - night * 0.6) * (1.0 - grey * 0.8),
		coverage = lerpf(COVERAGE_CLEAR, COVERAGE_OVERCAST, grey),
	}


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		var at := cam.global_position
		_clouds.global_position = Vector3(at.x, CLOUD_HEIGHT, at.z)
		_stars.global_position = at
	_update_colours()


func _update_colours() -> void:
	var c := cloud_colours()
	_cloud_mat.set_shader_parameter("lit_color", c.lit)
	_cloud_mat.set_shader_parameter("shade_color", c.shade)
	_cloud_mat.set_shader_parameter("glow_color", _sun.light_color)
	_cloud_mat.set_shader_parameter("glow", c.glow)
	_cloud_mat.set_shader_parameter("coverage", c.coverage)
	_star_mat.set_shader_parameter("night", _clock.night_factor())


func _layer(layer_name: String, mesh: Mesh, code: String) -> MeshInstance3D:
	var shader := Shader.new()
	shader.code = code
	var mat := ShaderMaterial.new()
	mat.shader = shader
	var mi := MeshInstance3D.new()
	mi.name = layer_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Follows the camera, so it must never be culled for sitting outside the view.
	mi.extra_cull_margin = 16384.0
	add_child(mi)
	return mi


static func _cloud_mesh() -> Mesh:
	var plane := PlaneMesh.new()
	plane.size = Vector2(CLOUD_SIZE, CLOUD_SIZE)
	return plane


static func _star_mesh() -> Mesh:
	var dome := SphereMesh.new()
	dome.radius = STAR_RADIUS
	dome.height = STAR_RADIUS * 2.0
	dome.radial_segments = 24
	dome.rings = 12
	return dome


static func _cloud_noise() -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.012
	noise.fractal_octaves = 4
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.generate_mipmaps = true
	tex.noise = noise
	return tex
