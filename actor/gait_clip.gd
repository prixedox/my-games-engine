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


## The clip at `path`, loaded once and shared; push_error and null if it isn't a clip for
## this skeleton.
static func get_clip(path: String) -> GaitClip:
	var clip := load(path) as GaitClip
	if clip == null or clip.bones.size() != BodyParts.Bone.size():
		push_error("GaitClip: %s is missing or not a gait clip for %d bones" % [path, BodyParts.Bone.size()])
		return null
	return clip


## The bone's rotation at `cycle` (0..1, wrapping).
func sample(bone: int, cycle: float) -> Quaternion:
	var samples: PackedVector4Array = bones[bone]
	var at := fposmod(cycle, 1.0) * samples.size()
	var i := int(at)
	var a := samples[i]
	var b := samples[(i + 1) % samples.size()]
	return Quaternion(a.x, a.y, a.z, a.w).slerp(Quaternion(b.x, b.y, b.z, b.w), at - i)
