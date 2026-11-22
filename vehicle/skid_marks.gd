class_name SkidMarks
extends MultiMeshInstance3D
## Dark tyre marks left by skidding wheels: a capped ring of strips lying on the road that
## fade out and are reused oldest first, all in one draw call. Cars find it through GROUP.

const GROUP := &"skid_marks"
const MAX_MARKS := 400
const LIFETIME := 40.0
const WIDTH := 0.17
const ALPHA := 0.6
const FADE_EVERY := 0.5
## Lifts the strips off the road so they do not flicker into it.
const LIFT := 0.015

var _born := PackedFloat32Array()
## Kept here too: the renderer's copy cannot be read back cheaply (or at all, headless).
var _strips: Array[Transform3D] = []
var _next := 0
var _count := 0
var _clock := 0.0
var _fade_s := 0.0


func _init() -> void:
	name = "SkidMarks"
	add_to_group(GROUP)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Marks never move once laid.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var quad := PlaneMesh.new()
	quad.size = Vector2.ONE
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("101010")
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 1.0
	quad.material = mat
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = quad
	multimesh.instance_count = MAX_MARKS
	multimesh.visible_instance_count = 0
	_born.resize(MAX_MARKS)
	_strips.resize(MAX_MARKS)


## Lays a strip from `from` to `to` (world space) on ground facing `normal`.
func add(from: Vector3, to: Vector3, normal: Vector3) -> void:
	var up := normal.normalized()
	var along := to - from
	along -= up * along.dot(up)
	var length := along.length()
	if length < 0.01:
		return
	var fwd := along / length
	var basis := Basis(up.cross(fwd) * WIDTH, up, fwd * length)
	_strips[_next] = Transform3D(basis, (from + to) / 2.0 + up * LIFT)
	multimesh.set_instance_transform(_next, _strips[_next])
	multimesh.set_instance_color(_next, Color(1, 1, 1, ALPHA))
	_born[_next] = _clock
	_next = (_next + 1) % MAX_MARKS
	_count = mini(_count + 1, MAX_MARKS)
	multimesh.visible_instance_count = _count


## How many strips are laid (at most MAX_MARKS).
func count() -> int:
	return _count


## Where strip `i` lies: centred between its ends, X across (WIDTH), Z along (its length).
func strip(i: int) -> Transform3D:
	return _strips[i]


## The opacity of strip `i`, fading from ALPHA to 0 over LIFETIME.
func alpha(i: int) -> float:
	return ALPHA * clampf(1.0 - (_clock - _born[i]) / LIFETIME, 0.0, 1.0)


func _process(delta: float) -> void:
	_clock += delta
	_fade_s += delta
	if _fade_s < FADE_EVERY:
		return
	_fade_s = 0.0
	for i in _count:
		multimesh.set_instance_color(i, Color(1, 1, 1, alpha(i)))
