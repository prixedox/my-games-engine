class_name GaitClip
extends Resource
## One looping step cycle from motion capture (see tools/mocap/cmu_clip.gd): a local rotation
## per skeleton bone at evenly spaced points of the cycle, starting as the left heel lands.
## Motion data from the CMU Graphics Lab Motion Capture Database, mocap.cs.cmu.edu.

const WALK := "res://addons/engine/actor/clips/walk.tres"
const JOG := "res://addons/engine/actor/clips/jog.tres"
const RUN := "res://addons/engine/actor/clips/run.tres"
const SPRINT := "res://addons/engine/actor/clips/sprint.tres"

## Metres covered in one cycle (two steps) on the engine's body.
@export var stride := 0.0
## The speed it was captured at, m/s.
@export var speed := 0.0
## One entry per bone: quaternions (x, y, z, w), one per sample.
@export var bones: Array[PackedVector4Array] = []

static var _loaded := {}


## The clip at `path`, loaded once and shared; push_error and null if it isn't a clip for
## this skeleton.
static func get_clip(path: String) -> GaitClip:
	# Held here: load() alone re-parses the .tres each time no one else holds the clip.
	if _loaded.has(path):
		return _loaded[path]
	var clip := load(path) as GaitClip
	if clip == null or clip.bones.size() != BodyParts.Bone.size():
		push_error("GaitClip: %s is missing or not a gait clip for %d bones" % [path, BodyParts.Bone.size()])
		return null
	_loaded[path] = clip
	return clip


## The bone's rotation at `cycle` (0..1, wrapping), on a smooth curve through the samples:
## straight lines between them would jolt the limb's speed at every one.
func sample(bone: int, cycle: float) -> Quaternion:
	var samples: PackedVector4Array = bones[bone]
	var n := samples.size()
	var at := fposmod(cycle, 1.0) * n
	var i := int(at)
	return _q(samples[i]).spherical_cubic_interpolate(
		_q(samples[(i + 1) % n]), _q(samples[(i - 1 + n) % n]), _q(samples[(i + 2) % n]), at - i)


static func _q(v: Vector4) -> Quaternion:
	return Quaternion(v.x, v.y, v.z, v.w)
