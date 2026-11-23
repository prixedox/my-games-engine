class_name BodyParts
extends RefCounted
## Skinned geometry for BodyMesh: one rest-pose skeleton shared by every person and
## lofted, shaped limbs and torso whose joint rings are weighted to both bones, so
## knees and elbows bend without gaps. Units are metres, feet at y = 0, facing -Z.
##
## A body mesh is built once per look (sex, build and outfit) and shared by everyone
## who wears it. Triangle budget per person, nearest LOD: body about 6,000 (head 2,200,
## hands 2 x 330, shoes 2 x 280), hair up to 900, skirt or cap about 350, so 7,400 at
## most; the automatic LODs halve that roughly every doubling of distance.

enum Bone {
	PELVIS, SPINE, CHEST, NECK, HEAD,
	L_UPPER_ARM, L_FOREARM, L_HAND, R_UPPER_ARM, R_FOREARM, R_HAND,
	L_THIGH, L_SHIN, L_FOOT, R_THIGH, R_SHIN, R_FOOT,
}

const BONE_NAMES: Array[String] = [
	"Pelvis", "Spine", "Chest", "Neck", "Head",
	"L_UpperArm", "L_Forearm", "L_Hand", "R_UpperArm", "R_Forearm", "R_Hand",
	"L_Thigh", "L_Shin", "L_Foot", "R_Thigh", "R_Shin", "R_Foot",
]
## Parent bone and offset from it at rest; -1 is the skeleton root.
const BONE_REST := [
	[-1, Vector3(0, 0.94, 0)], [Bone.PELVIS, Vector3(0, 0.08, 0)], [Bone.SPINE, Vector3(0, 0.2, 0)],
	[Bone.CHEST, Vector3(0, 0.27, 0)], [Bone.NECK, Vector3(0, 0.07, 0)],
	[Bone.CHEST, Vector3(-0.19, 0.24, 0)], [Bone.L_UPPER_ARM, Vector3(0, -0.29, 0)], [Bone.L_FOREARM, Vector3(0, -0.26, 0)],
	[Bone.CHEST, Vector3(0.19, 0.24, 0)], [Bone.R_UPPER_ARM, Vector3(0, -0.29, 0)], [Bone.R_FOREARM, Vector3(0, -0.26, 0)],
	[Bone.PELVIS, Vector3(-0.095, -0.04, 0)], [Bone.L_THIGH, Vector3(0, -0.42, 0)], [Bone.L_SHIN, Vector3(0, -0.4, 0)],
	[Bone.PELVIS, Vector3(0.095, -0.04, 0)], [Bone.R_THIGH, Vector3(0, -0.42, 0)], [Bone.R_SHIN, Vector3(0, -0.4, 0)],
]
## Finger bones, after the core ones (their indices follow Bone's): the four fingers curl as one from
## the knuckles, their tips from the middle joint, and the thumb on its own. Gait clips and poses keep to
## the core bones; a game's ready-made person may have no fingers at all and keeps open hands.
enum Finger { L_FINGERS = 17, L_TIPS, L_THUMB, R_FINGERS, R_TIPS, R_THUMB }
const FINGER_NAMES: Array[String] = ["L_Fingers", "L_FingerTips", "L_Thumb", "R_Fingers", "R_FingerTips", "R_Thumb"]
## As BONE_REST, matching where _hand draws the knuckles, the fingers' middle and the thumb's root.
const FINGER_REST := [
	[Bone.L_HAND, Vector3(-0.006, -0.048, 0)], [Finger.L_FINGERS, Vector3(0.0045, -0.0385, 0)], [Bone.L_HAND, Vector3(-0.002, 0.02, -0.03)],
	[Bone.R_HAND, Vector3(0.006, -0.048, 0)], [Finger.R_FINGERS, Vector3(-0.0045, -0.0385, 0)], [Bone.R_HAND, Vector3(0.002, 0.02, -0.03)],
]
## Sole height under the ankle bone; the gait keeps the lowest sole on the ground.
const ANKLE_HEIGHT := 0.08
const HEAD_CENTRE := Vector3(0, 1.68, -0.005)
const HEAD_RADII := HeadShape.RADII

## Body surfaces in order; BodyMesh puts one material on each.
enum Surface { TOP, LEGS, SKIN, FACE, SHOES }
enum Build { THIN, AVERAGE, HEAVY }

## Ring counts round a loft.
const TORSO_COLS := 24
const LIMB_COLS := 14
const SHOE_COLS := 14
## The arms hang this far outside their shoulder joints, clear of the ribs.
const ARM_OUT := 0.01
## Shading baked into vertex colours: folds and the insides of garments.
const FOLD := Color(0.8, 0.8, 0.8)
const BAND := Color(0.72, 0.72, 0.72)
const BELT := Color(0.16, 0.14, 0.13)
const METAL := Color(0.5, 0.5, 0.48)
const SOLE := Color(0.45, 0.45, 0.45)

static var _bodies: Dictionary = {}
static var _skin_binds: Skin
static var _hair: Dictionary = {}
static var _skirts: Dictionary = {}
static var _cap: ArrayMesh


static func skeleton() -> Skeleton3D:
	assert(Finger.L_FINGERS == Bone.size(), "finger bones must follow the core bones")
	var sk := Skeleton3D.new()
	sk.name = "Skeleton"
	var names := BONE_NAMES + FINGER_NAMES
	for i in names.size():
		sk.add_bone(names[i])
		var rest: Array = _rest(i)
		if rest[0] >= 0:
			sk.set_bone_parent(i, rest[0])
		sk.set_bone_rest(i, Transform3D(Basis(), rest[1]))
	sk.reset_bone_poses()
	return sk


## [parent, offset] of `bone`, core or finger.
static func _rest(bone: int) -> Array:
	return BONE_REST[bone] if bone < Bone.size() else FINGER_REST[bone - Bone.size()]


## Bone position in model space at rest.
static func rest_origin(bone: int) -> Vector3:
	var at := Vector3.ZERO
	var b := bone
	while b >= 0:
		var rest: Array = _rest(b)
		at += rest[1]
		b = rest[0]
	return at


static func skin_binds(sk: Skeleton3D) -> Skin:
	if _skin_binds == null:
		_skin_binds = sk.create_skin_from_rest_transforms()
	return _skin_binds


## The body for a look: `outfit` is one of BodyMesh's outfits or &"uniform".
static func body(female: bool, build: Build, outfit: StringName) -> ArrayMesh:
	var key := "%s:%d:%s" % [female, build, outfit]
	if _bodies.has(key):
		return _bodies[key]
	var shape := _shape(female, build)
	var b := SkinBuilder.new(Surface.size())
	var front := _torso(b, shape, outfit)
	_neck(b, shape)
	_head(b, female)
	for side: float in [-1.0, 1.0]:
		_arm(b, shape, side, outfit)
		_hand(b, shape, side)
		_leg(b, shape, side, outfit)
		_shoe(b, side, female)
	_garment_details(b, shape, outfit, front)
	var mesh := b.finish()
	_bodies[key] = mesh
	return mesh


## Proportions per sex and build: widths in metres, `limb` scales arm and leg girth.
static func _shape(female: bool, build: Build) -> Dictionary:
	var s := {
		female = female, shoulder = 0.2, chest_x = 0.172, chest_front = 0.112, bust = 0.0,
		waist = 0.148, belly = 0.0, hip = 0.168, seat = 0.112, limb = 1.0, neck = 1.0,
	}
	if female:
		s.merge({shoulder = 0.192, chest_x = 0.158, chest_front = 0.095, bust = 0.032,
			waist = 0.125, hip = 0.18, seat = 0.124, limb = 0.88, neck = 0.84}, true)
	match build:
		Build.THIN:
			s.waist -= 0.012
			s.belly -= 0.008
			s.chest_front -= 0.008
			s.hip -= 0.008
			s.limb *= 0.9
			s.neck *= 0.94
		Build.HEAVY:
			s.waist += 0.03
			s.belly += 0.045
			s.chest_front += 0.012
			s.chest_x += 0.012
			s.hip += 0.014
			s.seat += 0.01
			s.limb *= 1.12
			s.neck *= 1.12
	return s


## Shirt or jacket over the chest, trousers or skirt top over the hips. Returns the
## front-centre point of each shirt ring, for zips and buttons.
static func _torso(b: SkinBuilder, s: Dictionary, outfit: StringName) -> PackedVector3Array:
	var n: float = s.neck
	var w: float = s.waist
	var belly: float = s.belly
	var bust: float = s.bust
	var hem := 0.965
	match outfit:
		&"jacket_jeans":
			hem = 0.995
		&"uniform", &"skirt":
			hem = 1.015
	var top := [
		[1.535, 0.066 * n, 0.056 * n, 0.06 * n, 2.0, -0.004],
		[1.51, 0.13, 0.068, 0.076, 2.2],
		# Narrower than the shoulders themselves: the arm's cap rounds off the outside.
		[1.47, s.shoulder - 0.022, 0.085, 0.088, 2.6],
		[1.42, s.shoulder - 0.02, s.chest_front - 0.012 + bust * 0.3, 0.098, 2.6],
		[1.36, s.chest_x + 0.004, s.chest_front + bust * 0.8, 0.1, 2.5],
		[1.3, s.chest_x, s.chest_front + bust, 0.098, 2.4],
		[1.23, lerpf(s.chest_x, w, 0.45), s.chest_front - 0.006 + belly * 0.35 + bust * 0.2, 0.094, 2.3],
		[1.15, w + 0.003, 0.102 + belly * 0.8, 0.09, 2.3],
		[1.08, w, 0.1 + belly, 0.09, 2.3],
		[1.02, lerpf(w, s.hip, 0.6), 0.098 + belly * 0.75, 0.096 + (s.seat - 0.112) * 0.5, 2.3],
		[hem + 0.006, lerpf(w, s.hip, 0.9) + 0.008, 0.1 + belly * 0.6, s.seat - 0.004, 2.3],
		[hem, lerpf(w, s.hip, 0.9) + 0.008, 0.1 + belly * 0.6, s.seat - 0.004, 2.3],
		[hem - 0.004, lerpf(w, s.hip, 0.9) - 0.02, 0.08, s.seat - 0.03, 2.3],
	]
	var top_w := [
		{Bone.CHEST: 0.6, Bone.NECK: 0.4}, {Bone.CHEST: 1.0}, {Bone.CHEST: 1.0}, {Bone.CHEST: 1.0},
		{Bone.CHEST: 1.0}, {Bone.CHEST: 1.0}, {Bone.CHEST: 0.5, Bone.SPINE: 0.5}, {Bone.SPINE: 1.0},
		{Bone.SPINE: 0.75, Bone.PELVIS: 0.25}, {Bone.PELVIS: 0.55, Bone.SPINE: 0.45},
		{Bone.PELVIS: 0.75, Bone.SPINE: 0.25}, {Bone.PELVIS: 0.75, Bone.SPINE: 0.25}, {Bone.PELVIS: 0.8, Bone.SPINE: 0.2},
	]
	var hem_shade := BAND if outfit == &"tracksuit" or outfit == &"jacket_jeans" else Color.WHITE
	var top_c := [FOLD, Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE,
		Color.WHITE, Color.WHITE, Color.WHITE, hem_shade, hem_shade, FOLD]
	var rows := SkinBuilder.loft(top, TORSO_COLS, Transform3D())
	# Armpits and the sides under the arms sit in shade.
	var shade := func(r: int, c: int, p: Vector3) -> Color:
		var pit := smoothstep(0.11, 0.17, absf(p.x)) * smoothstep(1.24, 1.36, p.y) * (1.0 - smoothstep(1.4, 1.47, p.y))
		return (top_c[r] as Color) * lerpf(1.0, 0.72, pit)
	b.grid(Surface.TOP, rows, true, _torso_uv(), SkinBuilder.ring_weights(top_w), shade)
	var front := PackedVector3Array()
	for r in rows.size() - 2:
		front.append(rows[r][0])
	var belt := outfit == &"uniform" or outfit == &"skirt"
	var legs := [
		[1.05, w - 0.004, 0.096 + belly * 0.9, 0.088, 2.3],
		[1.02, lerpf(w, s.hip, 0.6) - 0.002, 0.096 + belly * 0.75, 0.094 + (s.seat - 0.112) * 0.5, 2.3],
		[0.99, lerpf(w, s.hip, 0.85), 0.094 + belly * 0.5, s.seat - 0.008, 2.3],
		[0.93, s.hip, 0.09 + belly * 0.3, s.seat, 2.3],
		[0.9, s.hip - 0.022, 0.07, s.seat - 0.02, 2.3],
		[0.885, 0.07, 0.05, 0.06, 2.2],
		[0.875, 0.02, 0.02, 0.02, 2.0],
	]
	var legs_w := [{Bone.SPINE: 0.6, Bone.PELVIS: 0.4}, {Bone.PELVIS: 0.55, Bone.SPINE: 0.45}, {Bone.PELVIS: 1.0},
		{Bone.PELVIS: 1.0}, {Bone.PELVIS: 1.0}, {Bone.PELVIS: 1.0}, {Bone.PELVIS: 1.0}]
	var legs_c := [Color.WHITE, BELT if belt else Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE, FOLD]
	b.grid(Surface.LEGS, SkinBuilder.loft(legs, TORSO_COLS, Transform3D()), true, _torso_uv(),
		SkinBuilder.ring_weights(legs_w), SkinBuilder.ring_colors(legs_c))
	return front


static func _neck(b: SkinBuilder, s: Dictionary) -> void:
	var n: float = s.neck
	var rings := [
		[1.635, 0.046 * n, 0.04 * n, 0.05 * n, 2.0, 0.012],
		[1.6, 0.05 * n, 0.048 * n, 0.054 * n, 2.0, 0.006],
		[1.55, 0.054 * n, 0.054 * n, 0.056 * n, 2.0, 0.002],
		[1.5, 0.062 * n, 0.056 * n, 0.06 * n, 2.0],
		[1.46, 0.08 * n, 0.06 * n, 0.066 * n, 2.0],
	]
	var weights := [{Bone.HEAD: 1.0}, {Bone.HEAD: 0.55, Bone.NECK: 0.45}, {Bone.NECK: 1.0},
		{Bone.NECK: 0.5, Bone.CHEST: 0.5}, {Bone.CHEST: 1.0}]
	var colors := [FOLD, Color(0.9, 0.9, 0.9), Color.WHITE, Color.WHITE, FOLD]
	var apple := 0.0 if s.female else 0.006
	var bulge := func(c: int, ring: Array) -> float: return apple if c == 0 and is_equal_approx(ring[0], 1.55) else 0.0
	b.grid(Surface.SKIN, SkinBuilder.loft(rings, LIMB_COLS, Transform3D(), bulge), true,
		SkinBuilder.loft_uv(LIMB_COLS, 0.0), SkinBuilder.ring_weights(weights), SkinBuilder.ring_colors(colors))


## The sculpted head (see HeadShape) wearing the face texture, and its ears.
static func _head(b: SkinBuilder, female: bool) -> void:
	var rows: Array[PackedVector3Array] = []
	for r in HeadShape.ROWS:
		var row := PackedVector3Array()
		row.resize(HeadShape.COLS)
		for c in HeadShape.COLS:
			row[c] = HEAD_CENTRE + HeadShape.point(float(c) / HeadShape.COLS, float(r) / (HeadShape.ROWS - 1), female)
		rows.append(row)
	var uv := func(r: int, c: int, _p: Vector3) -> Vector2: return Vector2(float(c) / HeadShape.COLS, float(r) / (HeadShape.ROWS - 1))
	b.grid(Surface.FACE, rows, true, uv, SkinBuilder.one_bone(Bone.HEAD), SkinBuilder.flat_color(Color.WHITE))
	var r := HeadShape.radii(female)
	for side: float in [-1.0, 1.0]:
		var ear := [
			[0.032, 0.004, 0.006, 0.006, 2.0],
			[0.026, 0.008, 0.016, 0.012, 2.4],
			[0.01, 0.009, 0.019, 0.014, 2.6],
			[-0.008, 0.008, 0.017, 0.012, 2.4],
			[-0.024, 0.007, 0.011, 0.01, 2.0],
			[-0.032, 0.003, 0.004, 0.004, 2.0],
		]
		# Set against the side of the head, leaning back and turned a little forward.
		var basis := Basis(Vector3.UP, side * 0.25) * Basis(Vector3.RIGHT, 0.22)
		var at := HEAD_CENTRE + Vector3(side * (r.x - 0.002), -0.006, 0.014)
		var ear_w := SkinBuilder.one_bone(Bone.HEAD)
		var cup := func(_r: int, c: int, _p: Vector3) -> Color:
			var outer := sin(TAU * c / 10.0) * side
			return Color(0.78, 0.74, 0.74) if outer > 0.3 else Color.WHITE
		b.grid(Surface.SKIN, SkinBuilder.loft(ear, 10, Transform3D(basis, at)), true, SkinBuilder.loft_uv(10, 0.0), ear_w, cup)


static func _arm(b: SkinBuilder, s: Dictionary, side: float, outfit: StringName) -> void:
	var k: float = s.limb
	var arm := [Bone.L_UPPER_ARM, Bone.L_FOREARM, Bone.L_HAND] if side < 0.0 else [Bone.R_UPPER_ARM, Bone.R_FOREARM, Bone.R_HAND]
	var o := ARM_OUT * side
	var cuff := 0.042 * k if outfit != &"tracksuit" else 0.036 * k
	var rings := [
		# The cap tucks into the slope of the shoulder rather than sitting on top of it.
		[1.482, 0.014 * k, 0.016 * k, 0.016 * k, 2.0, 0.0, o * 0.2 - side * 0.035],
		[1.474, 0.036 * k, 0.042 * k, 0.042 * k, 2.0, 0.0, o * 0.4 - side * 0.024],
		[1.452, 0.052 * k, 0.056 * k, 0.056 * k, 2.0, 0.0, o * 0.7 - side * 0.01],
		[1.41, 0.056 * k, 0.057 * k, 0.057 * k, 2.0, 0.0, o],
		[1.34, 0.051 * k, 0.054 * k, 0.051 * k, 2.0, 0.0, o],
		[1.26, 0.05 * k, 0.051 * k, 0.05 * k, 2.0, 0.0, o],
		[1.2, 0.047 * k, 0.046 * k, 0.051 * k, 2.0, 0.0, o],
		[1.165, 0.046 * k, 0.045 * k, 0.05 * k, 2.0, 0.0, o],
		[1.12, 0.049 * k, 0.05 * k, 0.046 * k, 2.0, 0.0, o],
		[1.03, 0.043 * k, 0.043 * k, 0.04 * k, 2.0, 0.0, o],
		[0.965, cuff + 0.002, cuff + 0.002, cuff + 0.002, 2.0, 0.0, o],
		[0.945, cuff, cuff, cuff, 2.0, 0.0, o],
		[0.94, 0.026, 0.028, 0.026, 2.0, 0.0, o],
	]
	var weights := [
		{Bone.CHEST: 0.6, arm[0]: 0.4}, {Bone.CHEST: 0.5, arm[0]: 0.5}, {Bone.CHEST: 0.3, arm[0]: 0.7}, {arm[0]: 1.0}, {arm[0]: 1.0},
		{arm[0]: 1.0}, {arm[0]: 0.75, arm[1]: 0.25}, {arm[0]: 0.35, arm[1]: 0.65}, {arm[1]: 1.0},
		{arm[1]: 1.0}, {arm[1]: 1.0}, {arm[1]: 0.8, arm[2]: 0.2}, {arm[1]: 0.5, arm[2]: 0.5},
	]
	var band := BAND if outfit == &"tracksuit" else Color(0.9, 0.9, 0.9)
	var colors := [Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE, FOLD, FOLD, Color.WHITE,
		Color.WHITE, band, band, FOLD]
	var xf := Transform3D(Basis(), Vector3(side * 0.19, 0, 0))
	# The outside of each sleeve faces the stripe in the cloth texture.
	var outer := 0.375 if side < 0.0 else -0.125
	b.grid(Surface.TOP, SkinBuilder.loft(rings, LIMB_COLS, xf), true, SkinBuilder.loft_uv(LIMB_COLS, outer),
		SkinBuilder.ring_weights(weights), SkinBuilder.ring_colors(colors))


## Palm towards the thigh, fingers together and a little curled, thumb in front.
static func _hand(b: SkinBuilder, s: Dictionary, side: float) -> void:
	var k := lerpf(1.0, s.limb, 0.5) * (0.92 if s.female else 1.0)
	var arm := [Bone.L_FOREARM, Bone.L_HAND] if side < 0.0 else [Bone.R_FOREARM, Bone.R_HAND]
	var x := side * (0.19 + ARM_OUT)
	var inward := -side
	var palm := [
		[0.97, 0.021 * k, 0.026 * k, 0.026 * k, 2.0],
		[0.935, 0.02 * k, 0.03 * k, 0.029 * k, 2.4],
		[0.9, 0.019 * k, 0.04 * k, 0.034 * k, 2.8],
		[0.866, 0.017 * k, 0.043 * k, 0.037 * k, 3.0, 0.0, inward * 0.002],
		[0.85, 0.014 * k, 0.04 * k, 0.034 * k, 2.6, 0.0, inward * 0.004],
		[0.844, 0.006, 0.026 * k, 0.022 * k, 2.0, 0.0, inward * 0.005],
	]
	var palm_w := [{arm[0]: 0.5, arm[1]: 0.5}, {arm[1]: 1.0}, {arm[1]: 1.0}, {arm[1]: 1.0}, {arm[1]: 1.0}, {arm[1]: 1.0}]
	var fingers: int = Finger.L_FINGERS if side < 0.0 else Finger.R_FINGERS
	# Five rings a finger, knuckle to tip: the knuckle shared with the hand, the middle joint at the third.
	var finger_w := SkinBuilder.ring_weights([
		{arm[1]: 0.5, fingers: 0.5}, {fingers: 1.0}, {fingers: 0.5, fingers + 1: 0.5}, {fingers + 1: 1.0}, {fingers + 1: 1.0},
	])
	var thumb_w := SkinBuilder.ring_weights([{arm[1]: 0.6, fingers + 2: 0.4}, {fingers + 2: 1.0}, {fingers + 2: 1.0}, {fingers + 2: 1.0}])
	b.grid(Surface.SKIN, SkinBuilder.loft(palm, 10, Transform3D(Basis(), Vector3(x, 0, 0))), true,
		SkinBuilder.loft_uv(10, 0.0), SkinBuilder.ring_weights(palm_w), SkinBuilder.flat_color(Color.WHITE))
	# Index to little finger, front to back: offset along Z, length.
	for f: Array in [[-0.027, 0.074], [-0.009, 0.082], [0.009, 0.078], [0.025, 0.064]]:
		var path := PackedVector3Array()
		for i in 5:
			var t := i / 4.0
			var curl := 0.6 * t * t
			path.append(Vector3(x + inward * (0.004 + 0.03 * curl), 0.862 - f[1] * t * (1.0 - 0.25 * curl), f[0] * k))
		var radius := func(t: float) -> float: return 0.0095 * k * (1.0 - 0.25 * t) if t < 0.95 else 0.004
		b.grid(Surface.SKIN, _tube_path(path, radius, 6), true, SkinBuilder.loft_uv(6, 0.0), finger_w,
			SkinBuilder.flat_color(Color(0.95, 0.93, 0.92)))
	var thumb := PackedVector3Array()
	for i in 4:
		var t := i / 3.0
		thumb.append(Vector3(x + inward * (0.008 + 0.012 * t), 0.93 - 0.055 * t, -0.03 * k - 0.016 * t))
	var thumb_r := func(t: float) -> float: return 0.012 * k * (1.0 - 0.3 * t) if t < 0.95 else 0.005
	b.grid(Surface.SKIN, _tube_path(thumb, thumb_r, 6), true, SkinBuilder.loft_uv(6, 0.0), thumb_w,
		SkinBuilder.flat_color(Color.WHITE))


static func _leg(b: SkinBuilder, s: Dictionary, side: float, outfit: StringName) -> void:
	var k: float = s.limb
	var leg := [Bone.L_THIGH, Bone.L_SHIN, Bone.L_FOOT] if side < 0.0 else [Bone.R_THIGH, Bone.R_SHIN, Bone.R_FOOT]
	var rings: Array
	var weights: Array
	var colors: Array
	var crease := 0.0
	if outfit == &"skirt":
		# Bare legs in tights: shaped thigh, knee, calf and ankle.
		rings = [
			[0.99, 0.06 * k, 0.07 * k, 0.08 * k, 2.0, 0.0, -side * 0.012], [0.92, 0.088 * k, 0.086 * k, 0.096 * k, 2.0, 0.0, -side * 0.01],
			[0.8, 0.08 * k, 0.078 * k, 0.084 * k, 2.0, 0.0, -side * 0.004],
			[0.66, 0.067 * k, 0.065 * k, 0.068 * k], [0.55, 0.054 * k, 0.055 * k, 0.054 * k], [0.49, 0.05 * k, 0.053 * k, 0.05 * k],
			[0.43, 0.048 * k, 0.047 * k, 0.054 * k], [0.35, 0.05 * k, 0.046 * k, 0.064 * k], [0.26, 0.042 * k, 0.04 * k, 0.05 * k],
			[0.17, 0.031, 0.031, 0.034], [0.12, 0.029, 0.03, 0.032], [0.095, 0.029, 0.03, 0.032],
		]
		weights = [{Bone.PELVIS: 0.7, leg[0]: 0.3}, {Bone.PELVIS: 0.35, leg[0]: 0.65}, {leg[0]: 1.0}, {leg[0]: 1.0},
			{leg[0]: 1.0}, {leg[0]: 0.5, leg[1]: 0.5}, {leg[0]: 0.15, leg[1]: 0.85}, {leg[1]: 1.0}, {leg[1]: 1.0},
			{leg[1]: 1.0}, {leg[1]: 0.6, leg[2]: 0.4}, {leg[2]: 1.0}]
		colors = [Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE,
			Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE]
	else:
		var hem_r := 0.06 * k
		var hem_y := 0.12
		if outfit == &"tracksuit":
			hem_r = 0.05 * k
			hem_y = 0.13
		rings = [
			[0.99, 0.06 * k, 0.07 * k, 0.08 * k, 2.0, 0.0, -side * 0.012], [0.92, 0.09 * k, 0.088 * k, 0.098 * k, 2.0, 0.0, -side * 0.01],
			[0.84, 0.088 * k, 0.086 * k, 0.09 * k, 2.0, 0.0, -side * 0.004],
			[0.7, 0.08 * k, 0.078 * k, 0.08 * k], [0.58, 0.07 * k, 0.068 * k, 0.07 * k], [0.51, 0.066 * k, 0.064 * k, 0.066 * k],
			[0.45, 0.064 * k, 0.062 * k, 0.066 * k], [0.34, 0.062 * k, 0.059 * k, 0.066 * k], [0.21, 0.06 * k, 0.057 * k, 0.06 * k],
			[hem_y + 0.04, 0.06 * k, 0.058 * k, 0.062 * k], [hem_y, hem_r, hem_r, hem_r + 0.002], [hem_y - 0.006, 0.042, 0.042, 0.044],
		]
		weights = [{Bone.PELVIS: 0.7, leg[0]: 0.3}, {Bone.PELVIS: 0.35, leg[0]: 0.65}, {leg[0]: 1.0}, {leg[0]: 1.0},
			{leg[0]: 1.0}, {leg[0]: 0.65, leg[1]: 0.35}, {leg[0]: 0.25, leg[1]: 0.75}, {leg[1]: 1.0}, {leg[1]: 1.0},
			{leg[1]: 1.0}, {leg[1]: 0.7, leg[2]: 0.3}, {leg[1]: 0.6, leg[2]: 0.4}]
		var hem_c := BAND if outfit == &"tracksuit" else Color.WHITE
		colors = [Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE, FOLD, Color.WHITE, Color.WHITE, Color.WHITE,
			Color.WHITE, hem_c, FOLD]
		if outfit == &"coat" or outfit == &"uniform":
			crease = 0.005
	var bulge := func(c: int, ring: Array) -> float:
		return crease if (c == 0 or c == LIMB_COLS / 2) and ring[0] < 0.88 else 0.0
	var xf := Transform3D(Basis(), Vector3(side * 0.095, 0, 0))
	var outer := 0.375 if side < 0.0 else -0.125
	b.grid(Surface.LEGS, SkinBuilder.loft(rings, LIMB_COLS, xf, bulge), true, SkinBuilder.loft_uv(LIMB_COLS, outer),
		SkinBuilder.ring_weights(weights), SkinBuilder.ring_colors(colors))


## A shoe from heel to toe with a flat sole: rings are [z, half width, top, bottom,
## squareness, -height of its centre]. Women's shoes stand on a low block heel.
static func _shoe(b: SkinBuilder, side: float, female: bool) -> void:
	var foot := Bone.L_FOOT if side < 0.0 else Bone.R_FOOT
	var w := 0.9 if female else 1.0
	var rings := [
		[0.087, 0.004, 0.006, 0.006, 2.0, -0.062],
		[0.085, 0.024 * w, 0.028, 0.028, 2.4, -0.062],
		[0.078, 0.036 * w, 0.048, 0.05, 3.0, -0.058],
		[0.05, 0.042 * w, 0.062, 0.056, 3.2, -0.056],
		[0.0, 0.044 * w, 0.064, 0.05, 3.2, -0.05],
		[-0.05, 0.047 * w, 0.044, 0.044, 3.2, -0.044],
		[-0.11, 0.049 * w, 0.034, 0.035, 3.2, -0.035],
		[-0.165, 0.045 * w, 0.027, 0.028, 3.0, -0.028],
		[-0.2, 0.035 * w, 0.02, 0.023, 2.6, -0.024],
		[-0.214, 0.016 * w, 0.01, 0.012, 2.2, -0.022],
		[-0.217, 0.003, 0.002, 0.002, 2.0, -0.022],
	]
	if female:
		# Narrow toe, a raised arch over the block heel.
		rings = [
			[0.082, 0.004, 0.006, 0.008, 2.0, -0.07], [0.08, 0.022, 0.03, 0.04, 2.4, -0.07], [0.072, 0.032, 0.045, 0.06, 3.0, -0.068], [0.04, 0.036, 0.055, 0.062, 3.2, -0.064],
			[0.0, 0.038, 0.05, 0.05, 3.0, -0.05], [-0.06, 0.04, 0.034, 0.038, 3.0, -0.038], [-0.12, 0.04, 0.025, 0.028, 3.0, -0.028],
			[-0.17, 0.034, 0.02, 0.022, 2.6, -0.022], [-0.2, 0.022, 0.014, 0.016, 2.2, -0.018], [-0.212, 0.01, 0.006, 0.008, 2.0, -0.016],
			[-0.214, 0.002, 0.002, 0.002, 2.0, -0.016],
		]
	var xf := Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(side * 0.095, 0, 0))
	var sole := func(_r: int, _c: int, p: Vector3) -> Color:
		return SOLE.lerp(Color.WHITE, smoothstep(0.012, 0.028, p.y))
	b.grid(Surface.SHOES, SkinBuilder.loft(rings, SHOE_COLS, xf), true, SkinBuilder.loft_uv(SHOE_COLS, 0.0),
		SkinBuilder.one_bone(foot), sole)


## Collars, zips, lapels, a jacket's welt and a belt buckle, by outfit.
static func _garment_details(b: SkinBuilder, s: Dictionary, outfit: StringName, front: PackedVector3Array) -> void:
	var n: float = s.neck
	var collar_w := SkinBuilder.ring_weights([{Bone.NECK: 0.5, Bone.CHEST: 0.5}, {Bone.CHEST: 0.8, Bone.NECK: 0.2},
		{Bone.CHEST: 1.0}, {Bone.CHEST: 1.0}])
	match outfit:
		&"tracksuit", &"skirt":
			# A stand-up collar (a soft round one on a blouse).
			var tall := 0.035 if outfit == &"tracksuit" else 0.018
			var rings := [
				[1.535 + tall, 0.07 * n, 0.064 * n, 0.07 * n, 2.0, 0.002],
				[1.53 + tall, 0.074 * n, 0.069 * n, 0.074 * n, 2.0, 0.002],
				[1.52, 0.078 * n, 0.07 * n, 0.076 * n, 2.0],
				[1.5, 0.11, 0.07, 0.08, 2.2],
			]
			b.grid(Surface.TOP, SkinBuilder.loft(rings, TORSO_COLS, Transform3D()), true, _torso_uv(),
				collar_w, SkinBuilder.ring_colors([BAND, Color.WHITE, Color.WHITE, Color.WHITE]))
		&"jacket_jeans", &"coat", &"uniform":
			# A collar turned down over the shoulders.
			var spread := 0.13 if outfit == &"coat" else (0.115 if outfit == &"jacket_jeans" else 0.09)
			var rings := [
				[1.585, 0.068 * n, 0.06 * n, 0.07 * n, 2.0, 0.004],
				[1.575, 0.074 * n, 0.064 * n, 0.077 * n, 2.0, 0.004],
				[1.53, spread * 0.75, 0.072, spread * 0.68, 2.2],
				[1.49, spread, 0.08, spread * 0.8, 2.4],
			]
			b.grid(Surface.TOP, SkinBuilder.loft(rings, TORSO_COLS, Transform3D()), true, _torso_uv(),
				collar_w, SkinBuilder.ring_colors([FOLD, Color.WHITE, Color.WHITE, BAND]))
	match outfit:
		&"tracksuit", &"jacket_jeans":
			_zip(b, front, 1.535 + (0.035 if outfit == &"tracksuit" else 0.0))
		&"coat":
			for side: float in [-1.0, 1.0]:
				_lapel(b, front, side)
		&"uniform":
			_buckle(b, s)


## A metal zip up the front centre, standing just proud of the cloth.
static func _zip(b: SkinBuilder, front: PackedVector3Array, top: float) -> void:
	var rows: Array[PackedVector3Array] = []
	for i in front.size():
		var p := front[i]
		if i == 0:
			p = Vector3(0, top, p.z - 0.008)
		rows.append(PackedVector3Array([p + Vector3(-0.005, 0, -0.003), p + Vector3(0, 0, -0.005), p + Vector3(0.005, 0, -0.003)]))
	var weights := func(r: int, _c: int, p: Vector3) -> Dictionary:
		if p.y > 1.42:
			return {Bone.CHEST: 1.0}
		if p.y > 1.2:
			return {Bone.CHEST: 0.5, Bone.SPINE: 0.5}
		return {Bone.SPINE: 0.6, Bone.PELVIS: 0.4}
	var uv := func(r: int, c: int, _p: Vector3) -> Vector2: return Vector2(0.5, 0.0)
	b.grid(Surface.SHOES, rows, false, uv, weights, SkinBuilder.flat_color(METAL))


## A coat's lapel: a flap from the collar down to the top button, lying on the chest.
static func _lapel(b: SkinBuilder, front: PackedVector3Array, side: float) -> void:
	var rows: Array[PackedVector3Array] = []
	for t: float in [0.0, 0.33, 0.66, 1.0]:
		var y := lerpf(1.5, 1.27, t)
		var inner := Vector3(side * lerpf(0.06, 0.0, t), y, 0)
		var outer := Vector3(side * lerpf(0.1, 0.03, t * t), y - 0.03, 0)
		var row := PackedVector3Array()
		for k: float in [0.0, 0.5, 1.0]:
			var p := inner.lerp(outer, k)
			p.z = _front_z(front, p.y) - 0.006 + 0.02 * absf(p.x) * absf(p.x) / 0.01
			row.append(p)
		if side > 0.0:
			row.reverse()
		rows.append(row)
	var uv := func(_r: int, c: int, p: Vector3) -> Vector2: return Vector2(0.4 + p.x, -p.y)
	b.grid(Surface.TOP, rows, false, uv, SkinBuilder.one_bone(Bone.CHEST), SkinBuilder.flat_color(Color(0.86, 0.86, 0.86)))


## The uniform's belt shows below the tunic; this is its buckle.
static func _buckle(b: SkinBuilder, s: Dictionary) -> void:
	var z := -(0.096 + float(s.belly) * 0.75) - 0.004
	var rows: Array[PackedVector3Array] = []
	for y: float in [1.032, 1.008]:
		rows.append(PackedVector3Array([Vector3(-0.025, y, z + 0.002), Vector3(0, y, z - 0.002), Vector3(0.025, y, z + 0.002)]))
	var uv := func(_r: int, _c: int, _p: Vector3) -> Vector2: return Vector2(0.5, 0.0)
	b.grid(Surface.SHOES, rows, false, uv, SkinBuilder.one_bone(Bone.PELVIS), SkinBuilder.flat_color(METAL))


## Round the torso the cloth texture runs from its middle (the coat's buttons, at the
## front) to just short of its sleeve stripes, so no stripe crosses the back.
static func _torso_uv() -> Callable:
	return func(_r: int, c: int, p: Vector3) -> Vector2: return Vector2(0.5 + 0.55 * c / TORSO_COLS, -p.y)


## How far forward the shirt front reaches at height y.
static func _front_z(front: PackedVector3Array, y: float) -> float:
	for i in front.size() - 1:
		if y <= front[i].y and y >= front[i + 1].y:
			return lerpf(front[i].z, front[i + 1].z, inverse_lerp(front[i].y, front[i + 1].y, y))
	return front[-1].z


## A round tube along `path`, `radius(t)` thick at t (0 at the start, 1 at the end).
static func _tube_path(path: PackedVector3Array, radius: Callable, cols: int) -> Array[PackedVector3Array]:
	var rows: Array[PackedVector3Array] = []
	for i in path.size():
		var ahead := path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]
		var axis := ahead.normalized()
		var side := axis.cross(Vector3.FORWARD if absf(axis.z) < 0.9 else Vector3.RIGHT).normalized()
		var up := side.cross(axis).normalized()
		var r: float = radius.call(float(i) / (path.size() - 1))
		var row := PackedVector3Array()
		for c in cols:
			var az := TAU * c / cols
			row.append(path[i] + (side * sin(az) - up * cos(az)) * r)
		rows.append(row)
	return rows


## Skinned to the head (long hair also to the neck and chest); a shell standing off
## the scalp, cut along a hairline, with an optional moustache.
static func hair(style: StringName, female: bool, moustache: bool) -> ArrayMesh:
	var key := "%s:%s:%s" % [style, female, moustache]
	if _hair.has(key):
		return _hair[key]
	var b := SkinBuilder.new(1)
	if style != &"none":
		HairShape.add(b, style, female)
	if moustache:
		_moustache(b)
	var mesh := b.finish()
	_hair[key] = mesh
	return mesh


## A full moustache over the upper lip, its ends drooping to the corners of the mouth.
static func _moustache(b: SkinBuilder) -> void:
	var path := PackedVector3Array()
	for i in 9:
		var t := i / 8.0
		var x := lerpf(-0.03, 0.03, t)
		var y := HeadShape.MOUTH_Y + 0.013 - 0.012 * pow(absf(x) / 0.03, 2.5)
		path.append(HEAD_CENTRE + HeadShape.surface_at(x, y, false) + Vector3(0, 0, -0.003))
	var radius := func(t: float) -> float: return 0.0055 * sin(PI * clampf(t, 0.04, 0.96)) + 0.001
	var rows := _tube_path(path, radius, 6)
	var uv := func(r: int, c: int, _p: Vector3) -> Vector2: return Vector2(float(c) / 6.0, float(r) / 8.0)
	b.grid(0, rows, true, uv, SkinBuilder.one_bone(Bone.HEAD), SkinBuilder.flat_color(Color.WHITE))


## A skirt from the waist: a coat's flares to the knee, a skirt hugs the hips.
static func skirt(kind: StringName) -> ArrayMesh:
	if _skirts.has(kind):
		return _skirts[kind]
	var coat := kind == &"coat"
	var top := 1.0 if coat else 1.04
	var bottom := 0.5 if coat else 0.47
	var rings := []
	for i in 7:
		var t := i / 6.0
		var y := lerpf(top, bottom, t)
		var rx := lerpf(0.172, 0.215, t) if coat else 0.155 + 0.03 * sin(PI * minf(t * 1.6, 1.0)) + 0.012 * t
		var rf := lerpf(0.112, 0.15, t) if coat else 0.1 + 0.015 * t
		var rb := lerpf(0.12, 0.158, t) if coat else 0.112 + 0.018 * sin(PI * minf(t * 1.6, 1.0))
		rings.append([y, rx, rf, rb, 2.3])
	rings.append([bottom - 0.004, rings[-1][1] - 0.015, rings[-1][2] - 0.015, rings[-1][3] - 0.015, 2.3])
	var rows := SkinBuilder.loft(rings, TORSO_COLS, Transform3D())
	var weights := func(r: int, _c: int, p: Vector3) -> Dictionary:
		var follow := sqrt(clampf(float(r) / 6.0, 0.0, 1.0)) * (0.85 if coat else 0.95)
		if follow <= 0.0:
			return {Bone.PELVIS: 1.0}
		# Each side follows its own thigh; the middle splits between the two, so the
		# hem neither tears at the centre nor lets a striding knee through the front.
		var left := 1.0 - smoothstep(-0.08, 0.08, p.x)
		return {Bone.PELVIS: 1.0 - follow, Bone.L_THIGH: follow * left, Bone.R_THIGH: follow * (1.0 - left)}
	var colors := func(r: int, _c: int, _p: Vector3) -> Color: return FOLD if r >= 6 else Color.WHITE
	var b := SkinBuilder.new(1)
	b.grid(0, rows, true, _torso_uv(), weights, colors)
	var mesh := b.finish()
	_skirts[kind] = mesh
	return mesh


## A peaked police cap: crown, band and a short visor.
static func cap() -> ArrayMesh:
	if _cap:
		return _cap
	var b := SkinBuilder.new(1)
	var crown := [
		[1.83, 0.02, 0.02, 0.02, 2.0, 0.0], [1.826, 0.104, 0.118, 0.122, 2.0, 0.005], [1.812, 0.116, 0.134, 0.128, 2.0, 0.003],
		[1.785, 0.105, 0.12, 0.118, 2.0], [1.755, 0.1, 0.114, 0.113, 2.0], [1.728, 0.1, 0.113, 0.112, 2.0],
		[1.722, 0.093, 0.106, 0.104, 2.0],
	]
	var colors := SkinBuilder.ring_colors([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE, Color(0.55, 0.55, 0.55), Color(0.55, 0.55, 0.55), FOLD])
	b.grid(0, SkinBuilder.loft(crown, TORSO_COLS, Transform3D(Basis(), Vector3(0, 0, -0.005))), true,
		SkinBuilder.loft_uv(TORSO_COLS, 0.0), SkinBuilder.one_bone(Bone.HEAD), colors)
	var visor := [[0.0, 0.085, 0.004, 0.004, 3.0], [-0.03, 0.08, 0.004, 0.004, 3.0], [-0.065, 0.06, 0.003, 0.003, 3.0]]
	b.grid(0, SkinBuilder.loft(visor, 12, Transform3D(Basis(Vector3.RIGHT, PI / 2.0 - 0.3), Vector3(0, 1.73, -0.112))), true,
		SkinBuilder.loft_uv(12, 0.0), SkinBuilder.one_bone(Bone.HEAD), SkinBuilder.flat_color(Color(0.2, 0.2, 0.2)))
	_cap = b.finish()
	return _cap
