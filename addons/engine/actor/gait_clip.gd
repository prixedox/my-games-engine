class_name GaitClip
extends RefCounted
## One looping step cycle from motion capture (see tools/mocap/cmu_clip.gd): a local rotation
## per skeleton bone at evenly spaced points of the cycle, starting as the left heel lands.
## Motion data from the CMU Graphics Lab Motion Capture Database, mocap.cs.cmu.edu.

const WALK := "res://addons/engine/actor/clips/walk.json"
const JOG := "res://addons/engine/actor/clips/jog.json"
const RUN := "res://addons/engine/actor/clips/run.json"

## Metres covered in one cycle (two steps) on the engine's body.
var stride := 0.0
## The speed it was captured at, m/s.
var speed := 0.0
## bone -> Array[Quaternion], one per sample.
var _frames: Array = []

static var _cache := {}


## The clip at `path`, read once and shared; push_error and null if it can't be read.
static func get_clip(path: String) -> GaitClip:
	if _cache.has(path):
		return _cache[path]
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (data is Dictionary and data.has("bones") and data.bones.size() == BodyParts.Bone.size()):
		push_error("GaitClip: %s is missing or not a gait clip for %d bones" % [path, BodyParts.Bone.size()])
		return null
	var clip := GaitClip.new()
	clip.stride = data.stride
	clip.speed = data.stride / data.seconds
	for samples: Array in data.bones:
		clip._frames.append(samples.map(func(q: Array) -> Quaternion: return Quaternion(q[0], q[1], q[2], q[3]).normalized()))
	_cache[path] = clip
	return clip


## The bone's rotation at `cycle` (0..1, wrapping).
func sample(bone: int, cycle: float) -> Quaternion:
	var samples: Array = _frames[bone]
	var at := fposmod(cycle, 1.0) * samples.size()
	var i := int(at)
	return (samples[i] as Quaternion).slerp(samples[(i + 1) % samples.size()], at - i)
