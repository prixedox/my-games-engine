extends SceneTree
## Converts one step cycle of a CMU motion capture take (ASF skeleton + AMC motion) into a
## looping gait clip for BodyMesh: per-bone local rotations on the engine skeleton.
##
## godot --headless -s tools/mocap/cmu_clip.gd -- <skeleton.asf> <take.amc> <res://.../clip.tres> [energy]
##
## `energy` (default 1) scales every bone's swing around its average pose over the cycle: 1.25
## pumps the arms and drives the knees a quarter harder, keeping the posture.
##
## Source data: CMU Graphics Lab Motion Capture Database, mocap.cs.cmu.edu (created with
## funding from NSF EIA-0196217). Free to use in products, not to resell as data.
##
## Retargeting: every CMU bone's world rotation is relative to CMU's rest pose (identity at
## rest), so an engine bone's world rotation is the CMU one carried into engine axes, times
## a fixed rotation from the engine bone's rest direction to the CMU bone's rest direction
## (CMU rests in a T-pose with the arms out, the engine with them down).
##
## Arms keep only where the elbow and wrist go, not CMU's twist about each bone: its elbow
## hinge is tilted and its upper arm turned in, which places the joints right but spins the
## palm and flops the wrist on a real hand. Each arm bone is swung straight from its rest
## direction to its captured one, so the palms face the body, and the wrist is held neutral.

const B := BodyParts.Bone
## ASF length units are 1/0.45 inch.
const UNIT_M := 0.0254 / 0.45
## Samples stored per cycle.
const SAMPLES := 40
## Engine bone -> the CMU bone whose rotation drives it.
const SOURCE := {
	B.PELVIS: "root", B.SPINE: "lowerback", B.CHEST: "thorax", B.NECK: "lowerneck", B.HEAD: "head",
	B.L_UPPER_ARM: "lhumerus", B.L_FOREARM: "lradius", B.L_HAND: "lhand",
	B.R_UPPER_ARM: "rhumerus", B.R_FOREARM: "rradius", B.R_HAND: "rhand",
	B.L_THIGH: "lfemur", B.L_SHIN: "ltibia", B.L_FOOT: "lfoot",
	B.R_THIGH: "rfemur", B.R_SHIN: "rtibia", B.R_FOOT: "rfoot",
}
## Bones whose rest direction is matched to the CMU bone's; the rest keep CMU's rest frame.
const ALIGN: Array[int] = [
	B.SPINE, B.CHEST, B.NECK, B.L_UPPER_ARM, B.L_FOREARM, B.L_HAND, B.R_UPPER_ARM, B.R_FOREARM, B.R_HAND,
	B.L_THIGH, B.L_SHIN, B.R_THIGH, B.R_SHIN,
]
## CMU faces +Z with its left on +X; the engine faces -Z with its left on -X.
const TO_ENGINE := Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1))

var bones := {}
var children := {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 3 and args.size() != 4:
		_fail("usage: -- <skeleton.asf> <take.amc> <res://.../clip.tres> [energy]")
		return
	var energy := float(args[3]) if args.size() == 4 else 1.0
	if energy <= 0.0:
		_fail("energy must be above 0, got %s" % args[3])
		return
	var err := _read_asf(args[0])
	if err != "":
		_fail(err)
		return
	var frames := _read_amc(args[1])
	if frames.is_empty():
		_fail("no frames read from %s" % args[1])
		return
	var poses: Array = []
	for f: Dictionary in frames:
		poses.append(_world(f))
	var plants := _left_plants(poses)
	if plants.size() < 2:
		_fail("found %d left heel strikes in %s, need 2 for a cycle" % [plants.size(), args[1]])
		return
	# The middle cycle: clear of starting and stopping.
	var k := (plants.size() - 2) / 2
	var a: int = plants[k]
	var b: int = plants[k + 1]
	var travel: Vector3 = poses[b].pos["root"] - poses[a].pos["root"]
	travel.y = 0.0
	var heading := Basis(Vector3.UP, -atan2(travel.x, travel.z))
	var scale := _engine_leg() / _cmu_leg()
	var clip := []
	for bone in B.size():
		clip.append([])
	for i in SAMPLES + 1:
		var t := lerpf(a, b, float(i) / SAMPLES)
		var local := _engine_pose(poses, t, heading)
		for bone in B.size():
			clip[bone].append(local[bone])
	_close_loop(clip)
	clip = _symmetric(clip)
	_energize(clip, energy)
	_smooth(clip)
	var out := GaitClip.new()
	# A wider swing covers more ground per step.
	out.stride = travel.length() * scale * energy
	out.speed = out.stride / ((b - a) / 120.0)
	for qs: Array in clip:
		var packed := PackedVector4Array()
		for q: Quaternion in qs.slice(0, SAMPLES):
			packed.append(Vector4(q.x, q.y, q.z, q.w))
		out.bones.append(packed)
	var saved := ResourceSaver.save(out, args[2])
	if saved != OK:
		_fail("cannot write %s: %s" % [args[2], error_string(saved)])
		return
	print("%s: cycle frames %d-%d (%.2f s), stride %.2f m at engine scale, %.2f m/s, trunk lean %.1f deg" % [
		args[1].get_file(), a, b, (b - a) / 120.0, out.stride, out.speed, _trunk_lean(poses, a, b, travel.normalized())])
	quit(0)


func _fail(message: String) -> void:
	push_error("cmu_clip: " + message)
	quit(1)


func _read_asf(path: String) -> String:
	var text := FileAccess.get_file_as_string(path)
	if text == "":
		return "cannot read %s" % path
	bones["root"] = {dir = Vector3.ZERO, length = 0.0, c = Basis(), dof = ["rx", "ry", "rz"]}
	var section := ""
	var cur := {}
	for raw in text.split("\n"):
		var line := raw.strip_edges()
		if line.begins_with(":"):
			section = line.split(" ")[0]
			continue
		var w := line.split(" ", false)
		if w.is_empty():
			continue
		if section == ":bonedata":
			match w[0]:
				"begin": cur = {dof = []}
				"name": cur.name = w[1]
				"direction": cur.dir = Vector3(float(w[1]), float(w[2]), float(w[3]))
				"length": cur.length = float(w[1]) * UNIT_M
				"axis": cur.c = _euler_xyz(Vector3(float(w[1]), float(w[2]), float(w[3])))
				"dof": cur.dof = Array(w.slice(1))
				"end": bones[cur.name] = cur
		elif section == ":hierarchy" and w[0] != "begin" and w[0] != "end":
			children[w[0]] = Array(w.slice(1))
	return "" if bones.size() > 20 else "only %d bones in %s" % [bones.size(), path]


func _read_amc(path: String) -> Array[Dictionary]:
	var frames: Array[Dictionary] = []
	var cur := {}
	for raw in FileAccess.get_file_as_string(path).split("\n"):
		var w := raw.strip_edges().split(" ", false)
		if w.is_empty() or raw.begins_with("#") or raw.begins_with(":"):
			continue
		if w.size() == 1 and w[0].is_valid_int():
			cur = {}
			frames.append(cur)
		else:
			cur[w[0]] = Array(w.slice(1)).map(func(s: String) -> float: return float(s))
	return frames


## World rotation (relative to rest) and end position of every CMU bone in one frame.
func _world(frame: Dictionary) -> Dictionary:
	var rot := {}
	var pos := {}
	var r: Array = frame["root"]
	rot["root"] = _euler_xyz(Vector3(r[3], r[4], r[5]))
	pos["root"] = Vector3(r[0], r[1], r[2]) * UNIT_M
	var queue: Array = ["root"]
	while not queue.is_empty():
		var parent: String = queue.pop_front()
		for child: String in children.get(parent, []):
			var bone: Dictionary = bones[child]
			var angles := Vector3.ZERO
			var values: Array = frame.get(child, [])
			for i in bone.dof.size():
				if i < values.size():
					angles["xyz".find(bone.dof[i].substr(1))] = values[i]
			rot[child] = rot[parent] * bone.c * _euler_xyz(angles) * bone.c.inverse()
			pos[child] = pos[parent] + rot[child] * bone.dir * bone.length
			queue.append(child)
	return {rot = rot, pos = pos}


## ASF/AMC angles in degrees, applied about X, then Y, then Z of the fixed frame.
static func _euler_xyz(deg: Vector3) -> Basis:
	var r := deg * PI / 180.0
	return Basis(Vector3(0, 0, 1), r.z) * Basis(Vector3(0, 1, 0), r.y) * Basis(Vector3(1, 0, 0), r.x)


## Frames where the left foot comes to rest after swinging: its ankle's ground speed drops
## below a third of its peak.
func _left_plants(poses: Array) -> Array[int]:
	var speeds: Array[float] = [0.0]
	for i in range(1, poses.size()):
		var d: Vector3 = poses[i].pos["ltibia"] - poses[i - 1].pos["ltibia"]
		speeds.append(Vector2(d.x, d.z).length() * 120.0)
	var peak: float = speeds.max()
	var plants: Array[int] = []
	var swinging := false
	for i in speeds.size():
		if speeds[i] > peak * 0.6:
			swinging = true
		elif swinging and speeds[i] < peak / 3.0:
			swinging = false
			plants.append(i)
	return plants


## Engine-local rotation of every bone at (fractional) frame `t`.
func _engine_pose(poses: Array, t: float, heading: Basis) -> Array[Quaternion]:
	var i := int(t)
	var f := t - i
	var global: Array[Basis] = []
	for bone in B.size():
		var src: String = SOURCE[bone]
		var q0: Quaternion = poses[i].rot[src].get_rotation_quaternion()
		var q1: Quaternion = poses[mini(i + 1, poses.size() - 1)].rot[src].get_rotation_quaternion()
		var cmu := Basis(q0.slerp(q1, f))
		var g := TO_ENGINE * heading * cmu * TO_ENGINE.inverse()
		if ALIGN.has(bone):
			g = g * _rest_offset(bone, src)
		global.append(g)
	var local: Array[Quaternion] = []
	for bone in B.size():
		var parent: int = BodyParts.BONE_REST[bone][0]
		var l := global[bone] if parent < 0 else global[parent].inverse() * global[bone]
		local.append(l.get_rotation_quaternion())
	for arm: Array in [[B.L_UPPER_ARM, B.L_FOREARM, B.L_HAND], [B.R_UPPER_ARM, B.R_FOREARM, B.R_HAND]]:
		_untwist_arm(local, arm[0], arm[1], arm[2])
	return local


## Rebuilds an arm's local rotations as pure swings that send each bone the same way.
static func _untwist_arm(local: Array[Quaternion], upper: int, fore: int, hand: int) -> void:
	var elbow_dir := local[upper] * Vector3.DOWN
	var wrist_dir := local[upper] * local[fore] * Vector3.DOWN
	local[upper] = Quaternion(Vector3.DOWN, elbow_dir.normalized())
	local[fore] = Quaternion(Vector3.DOWN, (local[upper].inverse() * wrist_dir).normalized())
	local[hand] = Quaternion.IDENTITY


## Turns the engine bone's rest direction onto the CMU bone's rest direction (in engine axes).
func _rest_offset(bone: int, src: String) -> Basis:
	var ours := _child_offset(bone).normalized()
	var theirs: Vector3 = (TO_ENGINE * bones[src].dir).normalized()
	var axis := ours.cross(theirs)
	if axis.length() < 1e-6:
		return Basis()
	return Basis(axis.normalized(), ours.angle_to(theirs))


static func _child_offset(bone: int) -> Vector3:
	for i in BodyParts.BONE_REST.size():
		if BodyParts.BONE_REST[i][0] == bone:
			return BodyParts.BONE_REST[i][1]
	# Hands have no child bone: they hang straight down at rest.
	return Vector3.DOWN


## Spreads the small mismatch between the cycle's last and first pose over the whole cycle,
## so the loop has no pop.
static func _close_loop(clip: Array) -> void:
	for qs: Array in clip:
		var gap: Quaternion = (qs[qs.size() - 1] as Quaternion).inverse() * (qs[0] as Quaternion)
		for i in qs.size():
			qs[i] = (qs[i] as Quaternion) * Quaternion.IDENTITY.slerp(gap, float(i) / (qs.size() - 1))


## Capture jitter shows as kinks that jolt a limb's speed; the upper body takes a wider filter
## than the legs, whose timing keeps the feet planted.
const SMOOTH_UPPER: Array[float] = [1.0, 4.0, 6.0, 4.0, 1.0]
const SMOOTH_LEGS: Array[float] = [1.0, 2.0, 1.0]
const LEG_BONES: Array[int] = [B.L_THIGH, B.L_SHIN, B.L_FOOT, B.R_THIGH, B.R_SHIN, B.R_FOOT, B.PELVIS]


## Filters every bone's track round the loop (the last sample repeats the first).
static func _smooth(clip: Array) -> void:
	for bone in clip.size():
		var kernel := SMOOTH_LEGS if LEG_BONES.has(bone) else SMOOTH_UPPER
		var qs: Array = clip[bone]
		var n := qs.size() - 1
		var out := []
		for i in n:
			var centre: Quaternion = qs[i]
			var sum := Vector4.ZERO
			for k in kernel.size():
				var q: Quaternion = qs[posmod(i + k - kernel.size() / 2, n)]
				# q and -q are one rotation; add them all on the centre's side.
				var v := Vector4(q.x, q.y, q.z, q.w)
				if v.dot(Vector4(centre.x, centre.y, centre.z, centre.w)) < 0.0:
					v = -v
				sum += v * kernel[k]
			sum = sum.normalized()
			out.append(Quaternion(sum.x, sum.y, sum.z, sum.w))
		out.append(out[0])
		clip[bone] = out


## Scales each bone's rotation away from its mean over the cycle by `energy`.
static func _energize(clip: Array, energy: float) -> void:
	if is_equal_approx(energy, 1.0):
		return
	for qs: Array in clip:
		var mean := _mean(qs)
		for i in qs.size():
			var d := (mean.inverse() * (qs[i] as Quaternion)).normalized()
			if d.w < 0.0:
				d = -d
			var angle := d.get_angle()
			if angle > 1e-4:
				qs[i] = mean * Quaternion(d.get_axis().normalized(), angle * energy)


## A rotation near the middle of `qs` (they're close together, so a normalized sum does).
static func _mean(qs: Array) -> Quaternion:
	var first: Quaternion = qs[0]
	var sum := Vector4.ZERO
	for q: Quaternion in qs:
		var v := Vector4(q.x, q.y, q.z, q.w)
		sum += v if v.dot(Vector4(first.x, first.y, first.z, first.w)) >= 0.0 else -v
	sum = sum.normalized()
	return Quaternion(sum.x, sum.y, sum.z, sum.w)


## Mean forward lean of the trunk (hips to the base of the neck) over frames a..b, degrees.
static func _trunk_lean(poses: Array, a: int, b: int, ahead: Vector3) -> float:
	var sum := 0.0
	for i in range(a, b):
		var line: Vector3 = poses[i].pos["lowerneck"] - poses[i].pos["root"]
		sum += atan2(line.dot(ahead), line.y)
	return rad_to_deg(sum / (b - a))


## Averages each pose with the mirror image of the pose half a cycle later (left and right
## swapped). One actor's quirks, such as a constant lean or twist to one side, cancel out;
## the step itself is kept.
static func _symmetric(clip: Array) -> Array:
	var n: int = clip[0].size() - 1
	var out := []
	for bone in B.size():
		var twin := _twin(bone)
		var samples := []
		for i in n + 1:
			var other: Quaternion = clip[twin][(i + n / 2) % n]
			var mirrored := Quaternion(other.x, -other.y, -other.z, other.w)
			samples.append((clip[bone][i % n] as Quaternion).slerp(mirrored, 0.5))
		out.append(samples)
	return out


## The same bone on the other side, or itself on the midline.
static func _twin(bone: int) -> int:
	var name: String = BodyParts.BONE_NAMES[bone]
	if name.begins_with("L_"):
		return BodyParts.BONE_NAMES.find("R_" + name.substr(2))
	if name.begins_with("R_"):
		return BodyParts.BONE_NAMES.find("L_" + name.substr(2))
	return bone


func _cmu_leg() -> float:
	return bones["lfemur"].length + bones["ltibia"].length


static func _engine_leg() -> float:
	return -BodyParts.BONE_REST[B.L_SHIN][1].y - BodyParts.BONE_REST[B.L_FOOT][1].y
