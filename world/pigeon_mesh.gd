class_name PigeonMesh
extends RefCounted
## One small grey pigeon facing +Z, its wings flapping in the vertex shader. A wing
## vertex carries its side in UV.x (-1 left, +1 right, 0 on the body); instance
## custom data .r switches the flapping on, .g offsets its phase.

const _SHADER := "shader_type spatial;
render_mode cull_disabled;
void vertex() {
	float side = UV.x;
	if (side != 0.0) {
		float flap = INSTANCE_CUSTOM.r;
		float angle = side * sin(TIME * 22.0 + INSTANCE_CUSTOM.g * 6.28) * 0.9 * flap;
		// Folded close to the body on the ground, spread and beating in flight.
		float reach = abs(VERTEX.x) * mix(0.25, 1.0, flap);
		VERTEX.x = side * reach * cos(angle);
		VERTEX.y += reach * sin(angle);
	}
}
void fragment() {
	// Vertex colours are written in sRGB.
	ALBEDO = pow(COLOR.rgb, vec3(2.2));
	ROUGHNESS = 0.9;
}
"

const GREY := Color("7a7e88")
const DARK := Color("4a4e58")
const NECK := Color("5a7a72")

static var _mesh: ArrayMesh


static func mesh() -> ArrayMesh:
	if _mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		# Body: a squashed diamond from tail to breast, then the head.
		var tail := Vector3(0, 0.16, -0.17)
		var breast := Vector3(0, 0.14, 0.09)
		var back := Vector3(0, 0.22, -0.02)
		var belly := Vector3(0, 0.08, -0.02)
		var left := Vector3(-0.06, 0.15, -0.02)
		var right := Vector3(0.06, 0.15, -0.02)
		for tri: Array in [[tail, back, left], [tail, right, back], [tail, left, belly], [tail, belly, right],
				[breast, left, back], [breast, back, right], [breast, belly, left], [breast, right, belly]]:
			_tri(st, tri, GREY, 0.0)
		var head := Vector3(0, 0.25, 0.12)
		for tri: Array in [[breast, back, head], [breast, head, left], [breast, right, head]]:
			_tri(st, tri, NECK, 0.0)
		# Legs, so a standing bird does not hover.
		for x: float in [-0.02, 0.02]:
			_tri(st, [Vector3(x, 0.0, 0.0), Vector3(x, 0.1, -0.02), Vector3(x, 0.1, 0.02)], Color("b05a50"), 0.0)
		for side: float in [-1.0, 1.0]:
			var root_front := Vector3(side * 0.04, 0.19, 0.05)
			var root_back := Vector3(side * 0.04, 0.19, -0.09)
			var tip := Vector3(side * 0.32, 0.19, -0.1)
			_tri(st, [root_front, tip, root_back], DARK, side)
		_mesh = st.commit()
		var mat := ShaderMaterial.new()
		var shader := Shader.new()
		shader.code = _SHADER
		mat.shader = shader
		_mesh.surface_set_material(0, mat)
	return _mesh


static func _tri(st: SurfaceTool, points: Array, colour: Color, side: float) -> void:
	var n := ((points[1] - points[0]) as Vector3).cross(points[2] - points[0]).normalized()
	for p: Vector3 in points:
		st.set_color(colour)
		st.set_normal(n)
		st.set_uv(Vector2(side, 0))
		st.add_vertex(p)
