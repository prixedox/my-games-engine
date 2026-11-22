class_name Wind
extends RefCounted
## Shaders for things the wind moves: tree crowns and trunks, grass tufts, laundry.
## All sway in the vertex shader from TIME and world position, so nothing is animated
## on the CPU and every copy can share one material.

## Sideways sway in metres at REFERENCE_HEIGHT above a tree's foot.
const TREE_SWAY := 0.12
const REFERENCE_HEIGHT := 6.0
## Grass tufts shrink away between these distances from the camera, in metres.
const GRASS_FADE := Vector2(38.0, 52.0)

## One gusting breeze shared by every shader, so neighbouring trees and tufts lean
## the same way at the same moment. `anchor` is a world position that sets the phase.
const _BREEZE := "
float breeze(vec3 anchor, float time) {
	float phase = dot(anchor.xz, vec2(0.071, 0.053));
	float gust = 0.65 + 0.35 * sin(time * 0.23 + anchor.x * 0.004);
	return (sin(time * 0.9 + phase) * 0.7 + sin(time * 2.1 + phase * 1.7) * 0.3) * gust;
}
const vec3 WIND_DIR = vec3(0.94, 0.0, 0.34);
"

## A tree's bend: sideways shift growing with the square of the height above its foot,
## identical for trunk and crown so the branches stay inside the leaves.
const _TREE_BEND := "
uniform float sway = 0.12;
uniform float reference_height = 6.0;
vec3 tree_bend(vec3 vertex, mat4 model, float time) {
	vec3 foot = model[3].xyz;
	float h = max(vertex.y, 0.0) / reference_height;
	vec3 world_shift = WIND_DIR * breeze(foot, time) * sway * h * h;
	return vertex + transpose(mat3(model)) * world_shift;
}
"

const _LEAF_SHADER := "shader_type spatial;
render_mode cull_disabled;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform float alpha_scissor = 0.4;
" + _BREEZE + _TREE_BEND + "
void vertex() {
	vec3 bent = tree_bend(VERTEX, MODEL_MATRIX, TIME);
	// Leaves flutter on top of the bend, each card at its own pace.
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float flutter = sin(TIME * 5.3 + dot(world, vec3(1.7, 2.3, 1.3))) * 0.035;
	VERTEX = bent + vec3(flutter, flutter * 0.6, -flutter);
}
void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	ALBEDO = tex.rgb * COLOR.rgb;
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	ROUGHNESS = 1.0;
}
"

const _BARK_SHADER := "shader_type spatial;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
" + _BREEZE + _TREE_BEND + "
void vertex() {
	VERTEX = tree_bend(VERTEX, MODEL_MATRIX, TIME);
}
void fragment() {
	ALBEDO = texture(albedo_tex, UV).rgb;
	ROUGHNESS = 0.9;
}
"

## Tufts lean from the root, and shrink to nothing past GRASS_FADE so a chunk of them
## never pops out at once. Normals point up so tufts shade like the lawn under them.
const _GRASS_SHADER := "shader_type spatial;
render_mode cull_disabled;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform float alpha_scissor = 0.35;
uniform vec2 fade = vec2(38.0, 52.0);
" + _BREEZE + "
void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float keep = 1.0 - smoothstep(fade.x, fade.y, distance(root, CAMERA_POSITION_WORLD));
	vec3 lean = WIND_DIR * (breeze(root * 3.1, TIME * 1.6) * 0.12 + 0.05) * VERTEX.y;
	VERTEX = (VERTEX + transpose(mat3(MODEL_MATRIX)) * lean) * keep;
	NORMAL = transpose(mat3(MODEL_MATRIX)) * vec3(0.0, 1.0, 0.0);
}
void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	ALBEDO = tex.rgb * COLOR.rgb;
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	ROUGHNESS = 1.0;
}
"

## Washing on a line: each garment swings out from the line, more towards its hem
## (UV.y runs 0 at the line to 1 at the hem). Colour comes from the vertices.
const _CLOTH_SHADER := "shader_type spatial;
render_mode cull_disabled;
" + _BREEZE + "
void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float swing = (breeze(world, TIME * 1.8) * 0.12 + sin(TIME * 4.0 + world.x * 2.0 + world.y) * 0.03) * UV.y;
	VERTEX.z += swing;
	VERTEX.x += swing * 0.3;
}
void fragment() {
	// Vertex colours are written in sRGB.
	ALBEDO = pow(COLOR.rgb, vec3(2.2));
	ROUGHNESS = 0.95;
}
"

static var _shaders: Dictionary = {}
static var _cloth: ShaderMaterial


## A tree crown material: cut-out leaf cards lit from both sides, tinted by vertex colour.
static func leaf_material(albedo: Texture2D) -> ShaderMaterial:
	var mat := _material(&"leaf", _LEAF_SHADER)
	mat.set_shader_parameter(&"albedo_tex", albedo)
	mat.set_shader_parameter(&"sway", TREE_SWAY)
	mat.set_shader_parameter(&"reference_height", REFERENCE_HEIGHT)
	return mat


## A trunk material that bends exactly as leaf_material's crown does.
static func bark_material(albedo: Texture2D) -> ShaderMaterial:
	var mat := _material(&"bark", _BARK_SHADER)
	mat.set_shader_parameter(&"albedo_tex", albedo)
	mat.set_shader_parameter(&"sway", TREE_SWAY)
	mat.set_shader_parameter(&"reference_height", REFERENCE_HEIGHT)
	return mat


static func grass_material(albedo: Texture2D) -> ShaderMaterial:
	var mat := _material(&"grass", _GRASS_SHADER)
	mat.set_shader_parameter(&"albedo_tex", albedo)
	mat.set_shader_parameter(&"fade", GRASS_FADE)
	return mat


## The one material every piece of washing shares.
static func cloth_material() -> ShaderMaterial:
	if _cloth == null:
		_cloth = _material(&"cloth", _CLOTH_SHADER)
	return _cloth


static func _material(key: StringName, code: String) -> ShaderMaterial:
	if not _shaders.has(key):
		var shader := Shader.new()
		shader.code = code
		_shaders[key] = shader
	var mat := ShaderMaterial.new()
	mat.shader = _shaders[key]
	return mat
