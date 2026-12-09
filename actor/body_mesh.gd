class_name BodyMesh
extends Node3D
## A low-poly person on a skeleton, feet at the origin, facing -Z. Every move is
## procedural: speed blends idle, walk and run; stances (aiming, a guard, fear, a
## jump) and one-shot moves (punches, a bat swing, recoil, a flinch, a collapse and
## a get-up) layer on top, and the pelvis drops so the lower sole touches the ground.

## What a person does with their hands while standing about.
enum Idle { PLAIN, ARMS_CROSSED, POCKETS, SMOKING, WATCH, TEXTING, CALLING }
## The habits idle_for hands out. A game of today adds Idle.TEXTING (thumbing a phone, head bowed over
## it) and Idle.CALLING (a phone at the ear); by default nobody carries one.
static var idles: Array[Idle] = [Idle.PLAIN, Idle.ARMS_CROSSED, Idle.POCKETS, Idle.SMOKING, Idle.WATCH]

const OUTFITS: Array[StringName] = [&"tracksuit", &"coat", &"jacket_jeans", &"skirt"]
const HAIRS: Array[StringName] = [&"mullet", &"short", &"bald", &"perm", &"bob", &"long"]
const MEN_OUTFITS: Array[StringName] = [&"tracksuit", &"coat", &"jacket_jeans"]
const WOMEN_OUTFITS: Array[StringName] = [&"skirt", &"coat", &"tracksuit", &"skirt", &"jacket_jeans"]
const MEN_HAIRS: Array[StringName] = [&"mullet", &"short", &"bald", &"perm", &"short"]
const WOMEN_HAIRS: Array[StringName] = [&"perm", &"bob", &"long"]
## Out of 100 townspeople.
const WOMEN_PER_100 := 40
const SKINS := PersonTex.SKINS
## Paler tones are commoner on the estate; indices into SKINS.
const TONE_ODDS: Array[int] = [0, 1, 1, 2, 2, 2, 3, 3, 4, 5]
const HAIR_COLORS: Array[Color] = [
	Color("4a3423"), Color("1e1a18"), Color("a8844e"), Color("8a8580"), Color("6a3a22"), Color("6e5638"),
]
const GREY := 3
const TROUSERS := Color("34343a")
const LEATHERS: Array[Color] = [Color("2b2420"), Color("3e2a1c"), Color("1c1c1e")]
const KNITS: Array[Color] = [Color("7a2a3a"), Color("2f6a6a"), Color("b08a3a"), Color("8a7aa0"), Color("c8c0b0")]
const TIGHTS: Array[Color] = [Color("6a5248"), Color("2a2426")]
const SKIRTS: Array[Color] = [Color("2a3044"), Color("3a3a3c"), Color("4a3428"), Color("5a2430")]
const TRAINERS := Color("e2e0da")
const LEATHER_SHOES := Color("2a2420")
const PUMPS: Array[Color] = [Color("4a1a20"), Color("1e1a1a"), Color("5a4030")]
const CAP := Color("3c4436")
const CIGARETTE := Color("e8e4d8")
## A phone: its case, and its screen, lit a little so it shows at night.
const PHONE_CASE := Color("1c1d20")
const PHONE_SCREEN := Color("6f8fb8")
const EMBER := Color("ff6a1a")
## Speeds (m/s) where the gait is all walk, jog, run and sprint clip; between them the
## clips blend.
const GAIT_WALK_SPEED := FootMotor.WALK_SPEED
const GAIT_JOG_SPEED := 3.0
const GAIT_RUN_SPEED := FootMotor.RUN_SPEED
const GAIT_SPRINT_SPEED := FootMotor.SPRINT_SPEED
## A clip played faster than it was captured also lengthens its stride a little (square
## root of the speed ratio, within these bounds), as people do, instead of only stepping faster.
const STRIDE_STRETCH_MIN := 0.8
const STRIDE_STRETCH_MAX := 1.3
## How fast the shown speed follows the real one, per second; hides start and stop pops.
const SPEED_EASE := 8.0
## Radians the upper arms swing out from the captured gait, walking and running (see
## _clear_of_body).
const ARM_SPREAD_WALK := 0.1
const ARM_SPREAD_RUN := 0.2
## How fast the gait pose follows the speed: about a third of a second from walk to run.
const GAIT_EASE := 3.5
## How fast a body settles into or out of its stride when starting and stopping.
const MOVING_EASE := 10.0
## Gravity on the body between footfalls of a running stride, m/s2: 1.5 g keeps the flight
## low (a sole clears the floor by about 6 cm at a run) yet smooth.
const STRIDE_GRAVITY := 14.7
## Leaning into turns and speed changes: radians per m/s^2 of the body's own acceleration, the most
## it leans each way, and how fast the measured velocity and lean settle (per second).
const LEAN_PER_ACCEL := 0.012
const LEAN_MAX := 0.22
const LEAN_BACK_MAX := 0.12
const LEAN_EASE := 8.0
## A jump in position faster than this (m/s) is a teleport, not movement.
const LEAN_TELEPORT_SPEED := 30.0
## How much of the motion's head tilt and nod is taken back while moving (1 = held level).
const HEAD_STEADY := 0.85
## How fast the arms come up to aim and drop again, per second.
const AIM_EASE := 18.0
## A hop off a kerb is shorter than this and keeps the gait going.
const AIR_DELAY := 0.12
## A standing jump leaves the ground crouched, holds it this long, then springs straight over
## SPRING_S: the push-off, shown in the air so the press is never held back.
const CROUCH_HOLD_S := 0.03
const SPRING_S := 0.08
## Rising faster than this is a jump, not a stumble off a kerb: tuck at once.
const TAKE_OFF_SPEED := 2.0
## How long the gun arm stays up after a shot fired without aiming.
const SHOT_RAISE_S := 0.8
## How long a pistol shot's kick lasts; see BodyClips.RECOILS for every gun.
const RECOIL_S: float = BodyClips.RECOILS[&"pistol"].length
const FLINCH_S := 0.5
const LAND_S := 0.35
## Furthest the head turns (neck and head together) to watch someone, radians.
const LOOK_MAX_YAW := 1.3
const EYE_HEIGHT := 1.62
## Between the eyes on the unposed body, a little inside the face so the near plane never clips it.
const EYE_REST := Vector3(0, BodyParts.HEAD_CENTRE.y, -0.07)
## Moving off to the side, the hips turn toward the way the body goes, up to this far (radians);
## the spine and chest turn back so the shoulders keep facing ahead.
const HIP_TWIST_MAX := 1.05
const HIP_TWIST_EASE := 8.0
## Moving more than this far from where it faces (radians), the body backpedals: the stride runs
## in reverse. Leaves it again under BACKPEDAL_LEAVE, so a diagonal does not flicker.
const BACKPEDAL_ENTER := 2.0
const BACKPEDAL_LEAVE := 1.83
## Slower than this (m/s) the way it moves is noise, and the hips settle straight.
const TWIST_MIN_SPEED := 0.4
## On uneven ground each sole reaches up or down to what is under it, at most this far (m); the
## pelvis sinks to the lower one. Eased at GROUND_EASE (1/s) so a kerb's edge does not pop.
const FOOT_REACH := 0.4
const GROUND_EASE := 15.0
## Dodges and patching ease into their pose this fast (s) and out over the last OUT_S of it.
const MOVE_IN_S := 0.08
const MOVE_OUT_S := 0.15
## One bite or sip: up to the mouth and back down.
const BITE_S := 1.6
## Seconds for a bench worker's hands to swap which one leads, and a kneeler's hand to dig and lift.
const WORK_S := 0.9
## Sitting down and lying down ease in and out at this rate.
const REST_EASE := 6.0
## The bed lie() rests on: its top this high above the body's floor.
const LIE_HEIGHT := 0.5
## How fast the guard comes up, and the heavy blow's tool is drawn up behind the head.
const GUARD_EASE := 14.0
const HEAVY_EASE := 8.0
const GUARD_BREAK_S := 0.8
const STAGGER_S := 1.0
## Dazed sways a second: side to side about this often, this far.
const STAGGER_HZ := 1.3
const STAGGER_SWAY := 0.14
## A hand's curl (0 open, 1 a closed fist) when it holds nothing, and how fast a hand closes or opens.
const GRIP_RELAXED := 0.25
const GRIP_RATE := 12.0
## Scale of a hidden head: zero would make the skin's matrices singular.
const HIDDEN_HEAD_SCALE := 0.001
## Seconds from `fall` until the body lies still, and from `get_up` until it stands.
const FALL_S := BodyClips.FALL_S
const GET_UP_S := BodyClips.GET_UP_S

const B := BodyParts.Bone
const LEGS := [[B.L_THIGH, B.L_SHIN, B.L_FOOT], [B.R_THIGH, B.R_SHIN, B.R_FOOT]]
const ARMS := [[B.L_UPPER_ARM, B.L_FOREARM, B.L_HAND], [B.R_UPPER_ARM, B.R_FOREARM, B.R_HAND]]
const GUN_ARM := [[B.R_UPPER_ARM, B.R_FOREARM, B.R_HAND]]
const FEET: Array[int] = [B.L_FOOT, B.R_FOOT]
## Heel and toe of a sole, under the ankle bone.
const SOLE: Array[Vector3] = [Vector3(0, -BodyParts.ANKLE_HEIGHT, 0.06), Vector3(0, -BodyParts.ANKLE_HEIGHT, -0.2)]
## Points that can touch the ground when the whole body tips over: bone, offset, radius.
const CONTACTS := [
	[B.L_FOOT, Vector3(0, -BodyParts.ANKLE_HEIGHT, 0.06), 0.0], [B.L_FOOT, Vector3(0, -BodyParts.ANKLE_HEIGHT, -0.2), 0.0],
	[B.R_FOOT, Vector3(0, -BodyParts.ANKLE_HEIGHT, 0.06), 0.0], [B.R_FOOT, Vector3(0, -BodyParts.ANKLE_HEIGHT, -0.2), 0.0],
	[B.L_FOOT, Vector3(0, -0.02, -0.12), 0.04], [B.R_FOOT, Vector3(0, -0.02, -0.12), 0.04],
	[B.L_SHIN, Vector3.ZERO, 0.06], [B.R_SHIN, Vector3.ZERO, 0.06],
	[B.PELVIS, Vector3.ZERO, 0.11], [B.SPINE, Vector3(0, 0.1, 0), 0.1], [B.CHEST, Vector3(0, 0.12, 0), 0.115],
	[B.HEAD, Vector3(0, 0.12, 0), 0.11],
	[B.L_FOREARM, Vector3.ZERO, 0.05], [B.R_FOREARM, Vector3.ZERO, 0.05],
	[B.L_HAND, Vector3(0, -0.06, 0), 0.03], [B.R_HAND, Vector3(0, -0.06, 0), 0.03],
]

## Arms up in the stance for what is `held`.
var aim_pose := false
## How far the aim points up (negative: down), radians; tilts the arms and head.
var aim_pitch := 0.0
## What the right hand holds, &"fists", &"bat" or &"pistol": picks the aim stance.
var held: StringName = &"fists":
	set(v):
		held = v
		_look = WeaponSpecs.look_of(v)
## Off the ground: the legs tuck while rising and reach down while falling.
var airborne := false
## Metres per second, up positive, while `airborne`.
var vertical_speed := 0.0
## Running scared: arms flail or cover the head.
var panic := false
## While `looking`, the head turns (within reach) toward this point in world space.
var look_at_point := Vector3.ZERO
var looking := false
var skeleton: Skeleton3D
## Collapses the head and everything on it (hair, cap) for a first-person view from inside it.
## A plain shadow-only ellipsoid stands in for it, so the shadow keeps a head (not its hair).
var head_hidden := false:
	set(v):
		head_hidden = v
		skeleton.set_bone_pose_scale(B.HEAD, Vector3.ONE * (HIDDEN_HEAD_SCALE if v else 1.0))
		if v and _head_shadow == null:
			_head_shadow = MeshInstance3D.new()
			_head_shadow.name = "HeadShadow"
			var ball := SphereMesh.new()
			ball.radius = 1.0
			ball.height = 2.0
			_head_shadow.mesh = ball
			_head_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			skeleton.add_child(_head_shadow)
		if _head_shadow:
			_head_shadow.visible = v
## Physics layers the feet stand on. 0 (the default, for crowds) keeps both soles on the flat floor at
## the body's origin; set, two rays a physics frame plant each foot on the ground under it.
var ground_mask := 0
## Pose at most this often, in seconds, catching up the time in one step; 0 poses every frame.
## Someone far off needs fewer poses than the player: Population sets it by distance.
var pose_every_s := 0.0
## Footsteps play this much louder (or quieter) than the usual; townspeople tread softly.
var step_db := -6.0

var _speed := 0.0
var _shown_speed := 0.0
## The speed that picks and blends the gait clips: slower than _shown_speed, since clips differ
## a lot (a walking elbow hangs, a running one bends past 90 degrees) and must morph, not snap.
var _gait_speed := 0.0
## How far into the gait (0 standing, 1 moving) the body is.
var _moving_w := 0.0
## The pelvis's lift above its rest height and its rate (see _ground), and the lift that kept
## the lowest sole on the floor last frame.
var _lift := 0.0
var _lift_rate := 0.0
var _lift_prev_needed := 0.0
var _last_pos := Vector3.INF
var _vel := Vector3.ZERO
## Eased acceleration in the body's own frame: x to the right, y forward.
var _lean_accel := Vector2.ZERO
var _phase := 0.0
var _hip_twist := 0.0
## World direction of the dodge under way, and its seconds gone and in all; 0 in all when none.
var _dodge_dir := Vector3.ZERO
var _dodge_t := 0.0
var _dodge_len := 0.0
var _patch_t := 0.0
var _patch_len := 0.0
var _act: StringName = &""
var _act_t := 0.0
var _act_len := 0.0
## What sit() or lie() asked for, and what is shown: they differ while one eases out before the next eases in.
var _rest: StringName = &""
var _rest_shown: StringName = &""
var _rest_w := 0.0
var _head_shadow: MeshInstance3D
## Left and right hand curl now, eased toward what the hands hold; open until the first frame poses them.
var _grip: Array[float] = [0.0, 0.0]
## Per foot (left, right): ground height relative to the body's origin and its normal, as last probed
## and as eased toward.
var _ground_goal: Array[float] = [0.0, 0.0]
var _ground_normal_goal: Array[Vector3] = [Vector3.UP, Vector3.UP]
var _foot_ground: Array[float] = [0.0, 0.0]
var _foot_normal: Array[Vector3] = [Vector3.UP, Vector3.UP]
var _backpedal := false
var _gait_a: GaitClip
var _gait_b: GaitClip
var _gait_t := 0.0
var _time := 0.0
var _seed := 0
var _idle := Idle.PLAIN
var _hand: BoneAttachment3D
var _rot: Array[Vector3] = []
var _aim_w := 0.0
var _raise_s := 0.0
var _look_w := 0.0
var _panic_w := 0.0
var _air_s := 0.0
var _air_w := 0.0
var _rise_w := 0.0
## This time in the air began with a jump, not a step off an edge.
var _jumped := false
## How much of a running leap (vs a standing hop) this jump is, fixed at take-off: in the air
## the player reports no ground speed.
var _jump_run_w := 0.0
## The leap leads with the right leg (the stride poses are written leading with the left).
var _jump_mirror := false
## The jump's phase (vertical speed over JUMP_SPEED) as last seen in the air: on landing the
## vertical speed drops to 0, which would throw the pose back to the top of the jump.
var _jump_r := 0.0
## Arm angles and their rates, following the posed arms on a spring through a jump and its
## landing so the arms swing and follow through rather than jumping between poses.
var _arm_at: Array[Vector3] = []
var _arm_rate: Array[Vector3] = []
var _drop_speed := 0.0
var _land_t := LAND_S
var _land_depth := 0.0
var _clip: Dictionary = {}
var _clip_t := 0.0
var _jab_next := true
var _pose_wait_s := 0.0
## The built-in weapon `held` is drawn as (WeaponSpecs.look_of), which picks the stance and recoil.
var _look: StringName = &"fists"
var _guard := false
var _guard_w := 0.0
var _heavy_hold := false
var _heavy_w := 0.0
var _broken_t := GUARD_BREAK_S
var _stagger_t := STAGGER_S
var _shot_t := INF
var _flinch_t := FLINCH_S
var _flinch_from := Vector2.ZERO
var _fallen := false
var _getting_up := false
var _down_clip: Dictionary = {}
var _down_t := 0.0
var _down_from: Array[Vector3] = []

## Ready-made people a game opted into (see use_people); empty means the built-in bodies.
static var _people: Array[PackedScene] = []


## Each trait has its own hash so outfits, faces and builds do not repeat together.
static func _roll(seed: int, what: String, sides: int) -> int:
	return posmod(hash([what, seed]), sides)


static func is_female(seed: int) -> bool:
	return _roll(seed, "sex", 100) < WOMEN_PER_100


static func build_for(seed: int) -> BodyParts.Build:
	var builds: Array[BodyParts.Build] = [BodyParts.Build.THIN, BodyParts.Build.AVERAGE, BodyParts.Build.AVERAGE, BodyParts.Build.HEAVY]
	return builds[_roll(seed, "build", builds.size())]


## Scale of the whole body: men 0.95 to 1.05, women 0.92 to 0.98.
static func height_for(seed: int) -> float:
	var t := _roll(seed, "height", 101) / 100.0
	return lerpf(0.92, 0.98, t) if is_female(seed) else lerpf(0.95, 1.05, t)


## 0 young, 1 middle-aged, 2 old.
static func age_for(seed: int) -> int:
	return _roll(seed, "age", 3)


static func outfit_for(seed: int) -> StringName:
	if is_female(seed):
		return WOMEN_OUTFITS[posmod(seed, WOMEN_OUTFITS.size())]
	return MEN_OUTFITS[posmod(seed, MEN_OUTFITS.size())]


static func hair_for(seed: int) -> StringName:
	if is_female(seed):
		return WOMEN_HAIRS[posmod(seed / 3, WOMEN_HAIRS.size())]
	return MEN_HAIRS[posmod(seed / 3, MEN_HAIRS.size())]


## Hashed rather than cycled, so habits do not repeat with outfits.
static func idle_for(seed: int) -> Idle:
	return idles[posmod(hash(["idle", seed]), idles.size())]


## From now on build() picks one of `scenes` by seed instead of assembling a body. Each is a
## person made by tools/people/make_person.py: a Skeleton3D with the engine's 17 bones at
## identity rest rotations, standing in the rest pose, with its meshes skinned to it.
## An empty array switches back to the built-in bodies.
static func use_people(scenes: Array[PackedScene]) -> void:
	_people = scenes


static func build(seed: int) -> BodyMesh:
	if not _people.is_empty():
		return _from_person(_people[posmod(seed, _people.size())], seed)
	var female := is_female(seed)
	var outfit := outfit_for(seed)
	var top: Material
	var legs: Material
	var shoes: Material
	match outfit:
		&"tracksuit":
			top = _textured(&"tracksuit", seed, 0.7, 1.5)
			legs = top
			shoes = _cloth(TRAINERS, 0.6)
		&"coat":
			top = _textured(&"coat", seed, 0.95, 2.5)
			legs = _cloth(TROUSERS, 0.85, PersonTex.cloth_normal(&"denim", 0, 1.0))
			shoes = _cloth(LEATHER_SHOES, 0.4)
		&"jacket_jeans":
			top = _cloth(LEATHERS[_roll(seed, "leather", LEATHERS.size())], 0.45, PersonTex.cloth_normal(&"uniform", 0, 1.5), 4.0)
			legs = _textured(&"denim", 0, 0.9, 2.5)
			shoes = _cloth(LEATHER_SHOES, 0.4)
		&"skirt":
			top = _cloth(KNITS[_roll(seed, "knit", KNITS.size())], 0.9, PersonTex.cloth_normal(&"tracksuit", 0, 2.0))
			legs = _cloth(TIGHTS[_roll(seed, "tights", TIGHTS.size())], 0.45)
	if female:
		shoes = _cloth(PUMPS[_roll(seed, "pumps", PUMPS.size())], 0.35)
	var hair := hair_for(seed)
	var age := age_for(seed)
	var colour := _hair_colour(seed, age)
	var moustache := not female and _roll(seed, "moustache", 10) < 3
	var beards: Array[int] = [0, 1, 1, 2]
	var beard := 0 if female else beards[_roll(seed, "beard", 4)] * mini(age, 1)
	var body := _assemble(seed, female, build_for(seed), outfit, top, legs, shoes)
	body._dress_face(seed, female, age, beard, colour)
	body.set_meta("outfit", outfit)
	body.set_meta("hair", hair)
	body._add_skinned("Hair", BodyParts.hair(hair, female, moustache), _hair_material(colour))
	match outfit:
		&"coat":
			body._add_skinned("CoatSkirt", BodyParts.skirt(&"coat"), top)
		&"skirt":
			var wool := _cloth(SKIRTS[_roll(seed, "skirt", SKIRTS.size())], 0.9, PersonTex.cloth_normal(&"coat", 0, 1.5))
			body._add_skinned("Skirt", BodyParts.skirt(&"skirt"), wool)
	body.skeleton.scale = Vector3.ONE * height_for(seed)
	return body


## A police officer: grey-green uniform under a peaked cap, often a moustache.
static func build_officer(seed: int) -> BodyMesh:
	var look := seed * 977 + 13
	var uniform := _textured(&"uniform", 0, 0.85, 2.0)
	var heavy := _roll(look, "build", 10) < 3
	var body := _assemble(look, false, BodyParts.Build.HEAVY if heavy else BodyParts.Build.AVERAGE, &"uniform",
		uniform, uniform, _cloth(Color("141414"), 0.3))
	var age := mini(age_for(look), 1)
	var colour := _hair_colour(look, age)
	body._dress_face(look, false, age, _roll(look, "beard", 2), colour)
	body.set_meta("outfit", &"uniform")
	body._add_skinned("Hair", BodyParts.hair(&"short", false, _roll(look, "moustache", 2) == 0), _hair_material(colour))
	body._add_skinned("Cap", BodyParts.cap(), _cloth(CAP, 0.8, PersonTex.cloth_normal(&"uniform", 0, 2.0)))
	body.skeleton.scale = Vector3.ONE * lerpf(0.98, 1.05, _roll(look, "height", 101) / 100.0)
	return body


static func _hair_colour(seed: int, age: int) -> Color:
	if age == 2 and _roll(seed, "grey", 3) > 0:
		return HAIR_COLORS[GREY]
	var i := _roll(seed, "hair colour", HAIR_COLORS.size() - 1)
	return HAIR_COLORS[i if i < GREY else i + 1]


static func _assemble(seed: int, female: bool, build: BodyParts.Build, outfit: StringName, top: Material, legs: Material, shoes: Material) -> BodyMesh:
	var body := _on_skeleton(BodyParts.skeleton(), seed)
	var mi := body._add_skinned("Body", BodyParts.body(female, build, outfit), null)
	mi.set_surface_override_material(BodyParts.Surface.TOP, top)
	mi.set_surface_override_material(BodyParts.Surface.LEGS, legs)
	mi.set_surface_override_material(BodyParts.Surface.SHOES, shoes)
	body.set_meta("female", female)
	body.set_meta("build", build)
	return body


## A body wearing a ready-made person's skeleton and meshes (see use_people).
static func _from_person(scene: PackedScene, seed: int) -> BodyMesh:
	var person := scene.instantiate()
	var found := person.find_children("*", "Skeleton3D", true, false)
	if found.size() != 1:
		person.free()
		push_error("BodyMesh: %s has %d skeletons, expected one" % [scene.resource_path, found.size()])
		return null
	var sk: Skeleton3D = found[0]
	for i in BodyParts.BONE_NAMES.size():
		if sk.find_bone(BodyParts.BONE_NAMES[i]) != i:
			person.free()
			push_error("BodyMesh: %s bone %d is not %s; make it with tools/people/make_person.py" % [scene.resource_path, i, BodyParts.BONE_NAMES[i]])
			return null
	sk.get_parent().remove_child(sk)
	person.free()
	sk.name = "Skeleton"
	sk.reset_bone_poses()
	var body := _on_skeleton(sk, seed)
	body.set_meta("person", scene.resource_path)
	return body


## A new body on `sk`, with the right-hand mount and its idle clock set from `seed`.
static func _on_skeleton(sk: Skeleton3D, seed: int) -> BodyMesh:
	var body := BodyMesh.new()
	body.name = "BodyMesh"
	body.skeleton = sk
	body.add_child(sk)
	body._hand = BoneAttachment3D.new()
	body._hand.name = "RightHand"
	body._hand.bone_name = BodyParts.BONE_NAMES[B.R_HAND]
	body.skeleton.add_child(body._hand)
	body._seed = seed
	body._rot.resize(BodyParts.BONE_NAMES.size())
	body._rot.fill(Vector3.ZERO)
	# Desynchronise idle fidgets so a crowd does not breathe in step.
	body._time = posmod(seed * 7919, 1000) / 100.0
	return body


## Skin tone on the hands, neck and ears, and the painted face to match.
func _dress_face(seed: int, female: bool, age: int, beard: int, hair_colour: Color) -> void:
	var tone := TONE_ODDS[_roll(seed, "tone", TONE_ODDS.size())]
	var lipstick := female and _roll(seed, "lipstick", 2) == 0
	var face := PersonTex.face(tone, female, age, beard, hair_colour, _roll(seed, "iris", PersonTex.IRISES.size()), lipstick)
	var mi: MeshInstance3D = skeleton.get_node("Body")
	mi.set_surface_override_material(BodyParts.Surface.SKIN, _cloth(SKINS[tone], 0.55))
	mi.set_surface_override_material(BodyParts.Surface.FACE, _face_material(face))


static var _hair_materials: Dictionary = {}
static var _materials: Dictionary = {}
static var _ember: StandardMaterial3D


## Shared per look: a material only one body holds is freed with it while the
## renderer still lists it. Vertex colours carry the baked folds and bands.
## `grain` repeats the normal map that many times round the body.
static func _cloth(color: Color, roughness: float, normal: Texture2D = null, grain := 1.0) -> StandardMaterial3D:
	var key := "flat:%s:%.2f:%s:%.1f" % [color.to_html(), roughness, normal.get_rid() if normal else 0, grain]
	if not _materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = roughness
		mat.vertex_color_use_as_albedo = true
		mat.uv1_scale = Vector3(grain, grain, 1.0)
		if normal:
			mat.normal_enabled = true
			mat.normal_texture = normal
		_materials[key] = mat
	return _materials[key]


static func _textured(kind: StringName, seed: int, roughness: float, bumps: float) -> StandardMaterial3D:
	var key := "tex:%s:%d" % [kind, seed]
	if not _materials.has(key):
		var mat := TexCache.material(kind, seed)
		mat.roughness = roughness
		mat.normal_enabled = true
		mat.normal_texture = PersonTex.cloth_normal(kind, seed, bumps)
		_materials[key] = mat
	return _materials[key]


static func _face_material(face: Texture2D) -> StandardMaterial3D:
	var key := "face:%s" % face.get_rid()
	if not _materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = face
		mat.roughness = 0.55
		mat.vertex_color_use_as_albedo = true
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_materials[key] = mat
	return _materials[key]


## Hair is an open shell, so its inside must render when seen from below.
static func _hair_material(color: Color) -> StandardMaterial3D:
	if not _hair_materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.albedo_texture = PersonTex.hair()
		mat.normal_enabled = true
		mat.normal_texture = PersonTex.hair_normal()
		mat.roughness = 0.6
		mat.vertex_color_use_as_albedo = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_hair_materials[color] = mat
	return _hair_materials[color]


## Glows on its own so a lit cigarette shows at night.
static func _ember_material() -> StandardMaterial3D:
	if _ember == null:
		_ember = StandardMaterial3D.new()
		_ember.albedo_color = EMBER
		_ember.emission_enabled = true
		_ember.emission = EMBER
		_ember.emission_energy_multiplier = 2.5
	return _ember


func _add_skinned(node_name: String, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	if mat:
		mi.material_override = mat
	skeleton.add_child(mi)
	mi.skeleton = NodePath("..")
	mi.skin = BodyParts.skin_binds(skeleton)
	return mi


## Follows the right hand bone; held items hang from it with the barrel along its -Y.
func right_hand() -> Node3D:
	return _hand


## Where the eyes are now, in world space, following the head through every pose; drawn
## (interpolated) position, so a camera placed here in _process does not jitter.
func eye_position() -> Vector3:
	var head := skeleton.get_bone_global_pose(B.HEAD)
	var from_head := EYE_REST - skeleton.get_bone_global_rest(B.HEAD).origin
	return skeleton.get_global_transform_interpolated() * (head.origin + head.basis.orthonormalized() * from_head)


## Where the hidden head would be, in the skeleton's space, shaped like it.
func _place_head_shadow() -> void:
	var head := skeleton.get_bone_global_pose(B.HEAD)
	var basis := head.basis.orthonormalized()
	var centre := head.origin + basis * (BodyParts.HEAD_CENTRE - skeleton.get_bone_global_rest(B.HEAD).origin)
	_head_shadow.transform = Transform3D(basis.scaled_local(HeadShape.RADII), centre)


## The habit shown while standing; a smoker gets a lit cigarette in the right hand, a texter or
## caller a phone.
func set_idle(style: Idle) -> void:
	_idle = style
	for item: String in ["Cigarette", "Phone"]:
		var old := _hand.get_node_or_null(item)
		if old:
			old.free()
	if style == Idle.TEXTING or style == Idle.CALLING:
		_hold_phone()
	if style != Idle.SMOKING:
		return
	var cig := Node3D.new()
	cig.name = "Cigarette"
	_hand.add_child(cig)
	# Pinched between the fingers, pointing out past the knuckles.
	cig.position = Vector3(0, -0.075, -0.035)
	MeshKit.add_box(cig, "Paper", Vector3(0.009, 0.009, 0.07), Vector3(0, 0, -0.025), MeshKit.flat(CIGARETTE))
	MeshKit.add_box(cig, "Ember", Vector3(0.01, 0.01, 0.008), Vector3(0, 0, -0.063), _ember_material())


## A phone in the right palm, its screen to the face of the hand.
func _hold_phone() -> void:
	var phone := Node3D.new()
	phone.name = "Phone"
	_hand.add_child(phone)
	phone.position = Vector3(0, -0.07, -0.02)
	MeshKit.add_box(phone, "Case", Vector3(0.07, 0.145, 0.009), Vector3(0, -0.0725, 0), MeshKit.flat(PHONE_CASE))
	MeshKit.add_box(phone, "Screen", Vector3(0.062, 0.13, 0.002), Vector3(0, -0.065, -0.0055), _screen_material())


static var _screen: StandardMaterial3D


static func _screen_material() -> StandardMaterial3D:
	if _screen == null:
		_screen = StandardMaterial3D.new()
		_screen.albedo_color = PHONE_SCREEN
		_screen.emission_enabled = true
		_screen.emission = PHONE_SCREEN
		_screen.emission_energy_multiplier = 0.6
	return _screen


func idle_style() -> Idle:
	return _idle


func set_speed(m_s: float) -> void:
	_speed = m_s


## A one-shot attack move: alternating jab and cross for &"fists"; for a &"bat" or &"crowbar",
## combo `step` 0 (the swing from the right shoulder), 1 (the back-swing returning across the body)
## or 2 (the overhead chop). Other weapons have only step 0.
func strike(weapon: StringName, step := 0) -> void:
	weapon = WeaponSpecs.look_of(weapon)
	var steps := BodyClips.TOOL_COMBO.size() if weapon in [&"bat", &"crowbar"] else 1
	if step < 0 or step >= steps:
		push_error("BodyMesh.strike: '%s' has no combo step %d, expected 0 to %d" % [weapon, step, steps - 1])
		return
	match weapon:
		&"fists":
			_clip = BodyClips.JAB if _jab_next else BodyClips.CROSS
			_jab_next = not _jab_next
		# A knife only stabs from the hand that holds it.
		&"knife":
			_clip = BodyClips.JAB
		# A throw: the arm drives forward and lets go.
		&"molotov", &"grenade":
			_clip = BodyClips.CROSS
		&"bat", &"crowbar":
			_clip = BodyClips.TOOL_COMBO[step]
		_:
			push_error("BodyMesh.strike: no strike move for '%s', expected fists, a blade, a bat or a throwable" % weapon)
			return
	_clip_t = 0.0


## A low sidestep or lunge toward `world_dir` (flat), lasting `seconds`; the game moves the body.
func dodge(world_dir: Vector3, seconds: float) -> void:
	var flat := Vector3(world_dir.x, 0.0, world_dir.z)
	if flat.length_squared() < 1e-6 or seconds <= 0.0:
		push_error("BodyMesh.dodge: needs a flat direction and a duration, got %s for %s s" % [world_dir, seconds])
		return
	_dodge_dir = flat.normalized()
	_dodge_t = 0.0
	_dodge_len = seconds


func is_dodging() -> bool:
	return _dodge_t < _dodge_len


## Both hands working on the left forearm, head bowed, for `seconds`: patching a suit, a bandage.
func patch(seconds: float) -> void:
	if seconds <= 0.0:
		push_error("BodyMesh.patch: needs a duration, got %s s" % seconds)
		return
	_patch_t = 0.0
	_patch_len = seconds


func is_patching() -> bool:
	return _patch_t < _patch_len


## The right hand brings food to the mouth every BITE_S seconds, for `seconds`. Only the arm and
## head move, so it works walking, standing or sitting.
func eat(seconds: float) -> void:
	_start_act(&"eat", seconds)


## As eat, but a cup raised higher with the head tipped back.
func drink(seconds: float) -> void:
	_start_act(&"drink", seconds)


## Both hands busy in front between waist and chest, head bowed, for `seconds`: crafting at a bench.
func work(seconds: float) -> void:
	_start_act(&"work", seconds)


## Down on the right knee with the right hand at the ground in front, for `seconds`: planting, harvesting.
func kneel(seconds: float) -> void:
	_start_act(&"kneel", seconds)


## The timed action under way: &"eat", &"drink", &"work" or &"kneel"; &"" when none.
func action() -> StringName:
	return _act if _act_t < _act_len else &""


func _start_act(act: StringName, seconds: float) -> void:
	if seconds <= 0.0:
		push_error("BodyMesh.%s: needs a duration, got %s s" % [act, seconds])
		return
	_act = act
	_act_t = 0.0
	_act_len = seconds


## Sits on a seat about 0.45 m high in front of the feet, until stand(). Whoever moves the body
## keeps it still meanwhile.
func sit() -> void:
	_rest = &"sit"


## Lies on its back on a bed LIE_HEIGHT high, the hips over the body's position, until stand().
func lie() -> void:
	_rest = &"lie"


## Gets up from sit() or lie().
func stand() -> void:
	_rest = &""


## &"sit" or &"lie" from sit() or lie() until stand() has eased the body back up; &"" otherwise.
func resting() -> StringName:
	return _rest_shown


## True from `strike` (or `release_heavy`) until the move has blended back out.
func is_striking() -> bool:
	return not _clip.is_empty() and _clip.get("strike", true)


## Seconds from the start of the strike playing now to the moment it lands: when to deal the hit.
func strike_contact_s() -> float:
	if not is_striking():
		push_error("BodyMesh.strike_contact_s: no strike is playing; call it after strike or release_heavy")
		return 0.0
	return _clip.contact


## Draws the tool up behind the head in both hands and holds it there until `release_heavy`.
func hold_heavy() -> void:
	_heavy_hold = true
	_clip = {}


## Lets the held heavy blow go: a two-handed chop straight down. Does nothing unless holding.
func release_heavy() -> void:
	if not _heavy_hold:
		return
	_heavy_hold = false
	_clip = BodyClips.HEAVY_CHOP
	_clip_t = 0.0


## Lowers a held heavy blow without striking: the arms ease back to what the body was doing.
func cancel_heavy() -> void:
	_heavy_hold = false


func is_holding_heavy() -> bool:
	return _heavy_hold


## Holds the tool across the body to block while `on`.
func set_guard(on: bool) -> void:
	_guard = on


func is_guarding() -> bool:
	return _guard


## A parry: the guard snaps out into the blow and back. Raises the guard if it was down.
func deflect() -> void:
	_guard = true
	_clip = BodyClips.DEFLECT
	_clip_t = 0.0


## The guard is beaten: it drops and the body stumbles back for GUARD_BREAK_S; the game moves it.
func guard_break() -> void:
	_guard = false
	_interrupt()
	_broken_t = 0.0


## A heavy hit taken: dazed, swaying on soft knees for STAGGER_S, whatever it was doing cut short.
func stagger() -> void:
	_interrupt()
	_stagger_t = 0.0


## True through a guard break's stumble or a stagger.
func is_staggered() -> bool:
	return _broken_t < GUARD_BREAK_S or _stagger_t < STAGGER_S


func _interrupt() -> void:
	_clip = {}
	_heavy_hold = false


## Reloads `weapon` (a gun) by hand; a strike cuts it short.
func reload(weapon: StringName) -> void:
	weapon = WeaponSpecs.look_of(weapon)
	match weapon:
		&"shotgun":
			_clip = BodyClips.RELOAD_SHOTGUN
		&"vosa", &"samopal", &"bolt_rifle":
			_clip = BodyClips.RELOAD_MAG
		&"pistol", &"sokol":
			_clip = BodyClips.RELOAD_PISTOL
		_:
			push_error("BodyMesh.reload: no reload move for '%s', expected a gun" % weapon)
			return
	_clip_t = 0.0


## True while a reload plays.
func is_reloading() -> bool:
	return _clip.get("reload", false)


## A gunshot: the gun arm comes up (if it was not already aiming) and kicks.
func shot() -> void:
	_shot_t = 0.0
	_raise_s = SHOT_RAISE_S


## A hit from `from` (world space): the body jolts away from it and recovers.
## Someone lying down does not react.
func flinch(from: Vector3) -> void:
	if _fallen:
		return
	var local := to_local(from)
	_flinch_from = Vector2(local.x, local.z).normalized()
	if _flinch_from == Vector2.ZERO:
		_flinch_from = Vector2(0, -1)
	_flinch_t = 0.0


## Collapses face down over about FALL_S seconds and lies still until `get_up` or `rise`.
func fall() -> void:
	if _fallen and not _getting_up:
		return
	_start_down(BodyClips.FALL)
	_getting_up = false
	_speed = 0.0
	_shown_speed = 0.0
	_gait_speed = 0.0
	_moving_w = 0.0


## Climbs back to its feet over GET_UP_S seconds; does nothing unless lying down.
func get_up() -> void:
	if not _fallen or _getting_up:
		return
	_start_down(BodyClips.GET_UP)
	_getting_up = true


## True from `fall` until standing again.
func is_down() -> bool:
	return _fallen


## Stands up at once, as after waking up somewhere else.
func rise() -> void:
	_fallen = false
	_getting_up = false
	rotation.x = 0.0
	position = Vector3.ZERO


func _start_down(clip: Dictionary) -> void:
	_fallen = true
	_rest = &""
	_rest_shown = &""
	_rest_w = 0.0
	_act_len = 0.0
	_down_clip = clip
	_down_t = 0.0
	_down_from = _rot.duplicate()
	_clip = {}
	_flinch_t = FLINCH_S
	_shot_t = INF
	_guard = false
	_heavy_hold = false
	_broken_t = GUARD_BREAK_S
	_stagger_t = STAGGER_S


func _process(delta: float) -> void:
	if pose_every_s > 0.0:
		_pose_wait_s += delta
		if _pose_wait_s < pose_every_s:
			return
		delta = _pose_wait_s
		_pose_wait_s = 0.0
	if _fallen:
		_animate_down(delta)
		if head_hidden:
			_place_head_shadow()
		return
	_time += delta
	_shown_speed = lerpf(_shown_speed, _speed, 1.0 - exp(-SPEED_EASE * delta))
	var s := _shown_speed
	_gait_speed = lerpf(_gait_speed, _speed, 1.0 - exp(-GAIT_EASE * delta))
	var run := clampf((s - FootMotor.WALK_SPEED) / (FootMotor.RUN_SPEED - FootMotor.WALK_SPEED), 0.0, 1.0)
	var was := _phase
	_pick_gait(_gait_speed)
	if _gait_a != null:
		var natural := lerpf(_gait_a.speed, _gait_b.speed, _gait_t)
		var stride := lerpf(_gait_a.stride, _gait_b.stride, _gait_t) \
			* clampf(sqrt(maxf(s, 0.05) / natural), STRIDE_STRETCH_MIN, STRIDE_STRETCH_MAX)
		_phase = wrapf(_phase + (-1.0 if _backpedal else 1.0) * TAU * s / stride * delta, 0.0, TAU)
	# Eased on its own: the speed's first eased step is its largest, and starting from a stand
	# swung the arms from the idle pose into the stride in a single frame.
	_moving_w = _ease(_moving_w, smoothstep(0.05, 0.9, s), MOVING_EASE, delta)
	var moving := _moving_w
	# A foot strikes at phase 0 and PI (see _add_gait); none while in the air.
	if moving > 0.5 and _air_w < 0.5 and floori(_phase / PI) != floori(was / PI):
		Sfx.footstep(global_position, step_db + lerpf(-2.0, 2.0, run))
	_rot.fill(Vector3.ZERO)
	_add_idle(1.0 - moving)
	_add_habit(1.0 - run)
	_add_gait(moving)
	_add_lean(1.0 - _air_w)
	_add_hip_twist(moving, delta)
	_panic_w = _ease(_panic_w, 1.0 if panic else 0.0, 4.0, delta)
	_add_panic(_panic_w * moving)
	_add_air(delta)
	_add_landing(delta)
	_swing_arms(delta)
	_add_look(delta)
	_add_aim(delta)
	_add_guard(delta)
	_add_heavy_hold(delta)
	_add_strike(delta)
	_add_rest(delta)
	_add_act(delta)
	_add_dodge(delta)
	_add_patch(delta)
	_add_stumble(delta)
	_add_stagger(delta)
	_add_recoil(delta)
	_add_flinch(delta)
	for bone in _rot.size():
		skeleton.set_bone_pose_rotation(bone, Quaternion.from_euler(_rot[bone]))
	_steady_head(HEAD_STEADY * moving * (1.0 - _aim_w) * (1.0 - _air_w))
	_close_hands(delta)
	if head_hidden:
		_place_head_shadow()
	# Once landed the soles are on the floor, even while the air pose is still fading out.
	_ground(1.0 - _air_w if airborne else 1.0, delta)
	if _rest_shown == &"lie":
		_place_lying()


## Measures this body's own velocity and acceleration, so whoever moves it (a player, a
## pedestrian, a network puppet) gets the lean without telling it anything.
func _physics_process(delta: float) -> void:
	if ground_mask != 0 and not _fallen:
		_probe_ground()
	var p := global_position
	var raw := (p - _last_pos) / delta if _last_pos.is_finite() else Vector3.ZERO
	_last_pos = p
	if raw.length() > LEAN_TELEPORT_SPEED:
		return
	var k := 1.0 - exp(-LEAN_EASE * delta)
	var accel := (_vel.lerp(raw, k) - _vel) / delta
	_vel = _vel.lerp(raw, k)
	var local := Basis(Vector3.UP, global_rotation.y).inverse() * accel
	_lean_accel = _lean_accel.lerp(Vector2(local.x, -local.z), k)


## Banks toward the inside of a turn and tips forward speeding up, back slowing down; the
## neck takes some of it back so the head stays nearer level.
func _add_lean(w: float) -> void:
	if w <= 0.0:
		return
	var roll := clampf(-_lean_accel.x * LEAN_PER_ACCEL, -LEAN_MAX, LEAN_MAX) * w
	var pitch := clampf(-_lean_accel.y * LEAN_PER_ACCEL, -LEAN_MAX, LEAN_BACK_MAX) * w
	_rot[B.PELVIS] += Vector3(0, 0, roll * 0.4)
	_rot[B.SPINE] += Vector3(pitch * 0.5, 0, roll * 0.3)
	_rot[B.CHEST] += Vector3(pitch * 0.5, 0, roll * 0.3)
	_rot[B.NECK] += Vector3(-pitch * 0.4, 0, -roll * 0.4)


## People keep their eyes level on the move: turns the head back toward upright by `w` (0..1)
## against the tilt and nod the body's motion gives it. Turning to look stays free.
func _steady_head(w: float) -> void:
	if w <= 0.0:
		return
	var parent := skeleton.get_bone_global_pose(B.NECK).basis.orthonormalized()
	var local := skeleton.get_bone_pose_rotation(B.HEAD)
	var up := (parent * Basis(local)).y
	var axis := up.cross(Vector3.UP)
	if axis.length() < 1e-5:
		return
	var level := Basis(axis.normalized(), up.angle_to(Vector3.UP) * w)
	skeleton.set_bone_pose_rotation(B.HEAD, (parent.inverse() * level * parent * Basis(local)).get_rotation_quaternion())


static func _ease(from: float, to: float, rate: float, delta: float) -> float:
	return lerpf(from, to, 1.0 - exp(-rate * delta))


## Breathing, a slow weight shift and a look around.
func _add_idle(w: float) -> void:
	if w <= 0.0:
		return
	var t := _time
	_rot[B.CHEST] += Vector3(0.025 * sin(t * 1.7), 0, 0) * w
	_rot[B.PELVIS] += Vector3(0, 0, 0.03 * sin(t * 0.5)) * w
	_rot[B.SPINE] += Vector3(0, 0, -0.03 * sin(t * 0.5)) * w
	_rot[B.HEAD] += Vector3(0.05 * sin(t * 0.31), 0.35 * sin(t * 0.21) * sin(t * 0.13), 0) * w
	for side in 2:
		var sign := -1.0 if side == 0 else 1.0
		# Relaxed arms hang beside the thighs, a little away from the hips, elbows only just soft.
		_rot[ARMS[side][0]] += Vector3(-0.03 + 0.02 * sin(t * 1.7 + sign), 0, sign * 0.11) * w
		_rot[ARMS[side][1]] += Vector3(0.12, 0, 0) * w
	# Weight on one leg: that knee locks, the other softens.
	var shift := sin(t * 0.5)
	_rot[B.L_SHIN] += Vector3(-0.08 * maxf(shift, 0.0), 0, 0) * w
	_rot[B.R_SHIN] += Vector3(-0.08 * maxf(-shift, 0.0), 0, 0) * w
	_rot[B.L_THIGH] += Vector3(0.04 * maxf(shift, 0.0), 0, -0.03 * shift) * w
	_rot[B.R_THIGH] += Vector3(0.04 * maxf(-shift, 0.0), 0, -0.03 * shift) * w


## The arms of the habit, kept up at a stroll; smokers draw on the cigarette and
## watch-wearers glance at it every few seconds.
func _add_habit(w: float) -> void:
	if w <= 0.0 or _idle == Idle.PLAIN:
		return
	match _idle:
		Idle.ARMS_CROSSED:
			_blend_arms(BodyClips.HABIT_CROSSED, w)
		Idle.POCKETS:
			_blend_arms(BodyClips.HABIT_POCKETS, w)
		Idle.SMOKING:
			var c := fmod(_time, 7.0)
			var puff := smoothstep(0.0, 0.7, c) * (1.0 - smoothstep(1.9, 2.6, c))
			_blend_arms(BodyClips.HABIT_SMOKE, w)
			_blend_arms(BodyClips.HABIT_PUFF, w * puff)
			_rot[B.HEAD] += Vector3(-0.1, 0.1, 0) * w * puff
		Idle.TEXTING:
			# The thumb taps: the phone hand nods a little, and now and then the eyes come up.
			var look_up := smoothstep(0.0, 0.5, fmod(_time, 11.0)) * (1.0 - smoothstep(1.5, 2.0, fmod(_time, 11.0)))
			_blend_arms(BodyClips.HABIT_TEXT, w)
			_rot[B.R_HAND] += Vector3(0.08 * sin(_time * 9.0), 0, 0) * w
			_rot[B.NECK] = _rot[B.NECK].lerp(BodyClips.TEXT_NECK, w * (1.0 - look_up))
			_rot[B.HEAD] = _rot[B.HEAD].lerp(BodyClips.TEXT_HEAD, w * (1.0 - look_up))
		Idle.CALLING:
			_blend_arms(BodyClips.HABIT_CALL, w)
			_rot[B.HEAD] += Vector3(0, 0, 0.12) * w
		Idle.WATCH:
			var c := fmod(_time, 9.0)
			var glance := smoothstep(0.0, 0.6, c) * (1.0 - smoothstep(2.4, 3.0, c))
			_blend_arms(BodyClips.HABIT_WATCH, w * glance)
			_rot[B.NECK] += Vector3(-0.25, -0.15, 0) * w * glance
			_rot[B.HEAD] = _rot[B.HEAD].lerp(Vector3(-0.3, -0.25, 0), w * glance)


func _blend_arms(pose: Dictionary, w: float) -> void:
	for bone: int in BodyClips.ARM_BONES:
		_rot[bone] = _rot[bone].lerp(pose.get(bone, Vector3.ZERO), w)



## Motion-captured walk, jog and run (GaitClip), blended by speed. The left heel lands at
## phase 0, the right about PI.
func _add_gait(w: float) -> void:
	if w <= 0.0 or _gait_a == null:
		return
	var cycle := _phase / TAU
	# A running arm bends and pumps higher, so it needs more room than a walking one.
	var spread := lerpf(ARM_SPREAD_WALK, ARM_SPREAD_RUN, smoothstep(GAIT_WALK_SPEED, GAIT_RUN_SPEED, _gait_speed))
	for bone in B.size():
		var q := _gait_a.sample(bone, cycle)
		# Strolling and steady running sit on one clip; sampling the other for nothing doubled the cost.
		if _gait_t > 0.0:
			q = q.slerp(_gait_b.sample(bone, cycle), _gait_t)
		var e := _hinge_euler(q) if HINGES.has(bone) else q.get_euler()
		_rot[bone] += _clear_of_body(bone, e, spread) * w


## Strafing and backpedalling: the measured velocity, taken against the way the body faces, turns the
## hips toward it or runs the stride backwards. Nobody has to say which way they move.
func _add_hip_twist(w: float, delta: float) -> void:
	var goal := 0.0
	if Vector2(_vel.x, _vel.z).length() > TWIST_MIN_SPEED:
		var off := angle_difference(global_rotation.y, atan2(-_vel.x, -_vel.z))
		_backpedal = absf(off) > (BACKPEDAL_LEAVE if _backpedal else BACKPEDAL_ENTER)
		var along := angle_difference(0.0, off + PI) if _backpedal else off
		goal = clampf(along, -HIP_TWIST_MAX, HIP_TWIST_MAX)
	else:
		_backpedal = false
	_hip_twist = _ease(_hip_twist, goal, HIP_TWIST_EASE, delta)
	var t := _hip_twist * w
	_rot[B.PELVIS].y += t
	_rot[B.SPINE].y -= t * 0.5
	_rot[B.CHEST].y -= t * 0.5


## True while moving away from where it faces, stepping backwards.
func is_backpedalling() -> bool:
	return _backpedal


## The capture's runner swung his forearms across his chest, which a slim body hid; a real one
## in a jacket takes the hands through the torso. Upper arms hang a little wider and forearms
## may not angle in toward the midline, so the arms pump beside the body.
static func _clear_of_body(bone: int, e: Vector3, spread: float) -> Vector3:
	# Z turns a left bone outward when negative, a right one when positive.
	var out := -1.0 if bone == B.L_UPPER_ARM or bone == B.L_FOREARM else 1.0
	if bone == B.L_UPPER_ARM or bone == B.R_UPPER_ARM:
		return e + Vector3(0, 0, spread * out)
	if bone == B.L_FOREARM or bone == B.R_FOREARM:
		return Vector3(e.x, e.y, out * maxf(e.z * out, 0.0))
	return e


## Elbows and knees are hinges, and their bends pass 90 degrees in a run, where YXZ angles
## lock and swap a bend about X for large turns about Y and Z that spin the limb whenever the
## pose is scaled or blended.
const HINGES: Array[int] = [B.L_FOREARM, B.R_FOREARM, B.L_SHIN, B.R_SHIN]


## The angles of a hinge bone's rotation `q`: its bend about X and a sideways lean about Z,
## read from where the bone points (no twist about Y, which a hinge does not have).
static func _hinge_euler(q: Quaternion) -> Vector3:
	var d := q * Vector3.DOWN
	return Vector3(atan2(-d.z, -d.y), 0.0, asin(clampf(d.x, -1.0, 1.0)))


## The two clips to blend at speed `s` and how far toward the second.
func _pick_gait(s: float) -> void:
	var walk := GaitClip.get_clip(GaitClip.WALK)
	var jog := GaitClip.get_clip(GaitClip.JOG)
	var run := GaitClip.get_clip(GaitClip.RUN)
	var sprint := GaitClip.get_clip(GaitClip.SPRINT)
	if walk == null or jog == null or run == null or sprint == null:
		_gait_a = null
		return
	if s < GAIT_JOG_SPEED:
		_gait_a = walk
		_gait_b = jog
		_gait_t = smoothstep(GAIT_WALK_SPEED, GAIT_JOG_SPEED, s)
	elif s < GAIT_RUN_SPEED:
		_gait_a = jog
		_gait_b = run
		_gait_t = smoothstep(GAIT_JOG_SPEED, GAIT_RUN_SPEED, s)
	else:
		_gait_a = run
		_gait_b = sprint
		_gait_t = smoothstep(GAIT_RUN_SPEED, GAIT_SPRINT_SPEED, s)


## Running scared: odd seeds clutch their head, even ones throw their arms about.
func _add_panic(w: float) -> void:
	if w <= 0.01:
		return
	var clutch := _seed % 2 == 1
	for side in 2:
		var sign := -1.0 if side == 0 else 1.0
		var p := _phase if side == 0 else _phase + PI
		var arm: Vector3
		var fore: Vector3
		if clutch:
			arm = Vector3(2.0 + 0.1 * sin(p), sign * 0.35, sign * 0.55)
			fore = Vector3(2.2, 0, 0)
		else:
			arm = Vector3(0.9 + 0.7 * sin(p + 0.5 * sin(2.3 * p)), 0, sign * (1.0 + 0.35 * sin(2.0 * p + sign)))
			fore = Vector3(0.6 + 0.5 * maxf(sin(p * 2.0), 0.0), 0, 0)
		_rot[ARMS[side][0]] = _rot[ARMS[side][0]].lerp(arm, w)
		_rot[ARMS[side][1]] = _rot[ARMS[side][1]].lerp(fore, w)
	_rot[B.SPINE] += Vector3(-0.12, 0, 0) * w
	# A glance back over the shoulder every couple of seconds.
	var back := smoothstep(0.6, 1.0, sin(_time * 2.7 + _seed))
	_rot[B.NECK] += Vector3(0, 0.5 * back, 0) * w
	_rot[B.HEAD] += Vector3(0.1, 0.8 * back, 0) * w


## Rising, one knee comes up and the arms lift; falling, both legs reach for the ground.
func _add_air(delta: float) -> void:
	if airborne:
		if _air_s == 0.0:
			_jumped = vertical_speed > TAKE_OFF_SPEED
			_jump_run_w = smoothstep(1.0, 3.0, _shown_speed)
			# The knee already swinging forward drives on to lead; the planted leg pushes off.
			_jump_mirror = _rot[B.R_THIGH].x > _rot[B.L_THIGH].x
		_air_s += delta
		_drop_speed = maxf(-vertical_speed, 0.0)
	else:
		if _air_s > AIR_DELAY:
			_land_t = 0.0
			_land_depth = clampf(_drop_speed / FootMotor.JUMP_SPEED, 0.35, 1.0)
			if _jumped:
				# A leap lands on the lead heel and runs on; only a hop sinks into the knees.
				_land_depth *= lerpf(1.0, 0.45, _jump_run_w)
		_air_s = 0.0
	var aloft := airborne and (_air_s > AIR_DELAY or vertical_speed > TAKE_OFF_SPEED)
	# A jump snaps into its pose: the press must show at once.
	_air_w = _ease(_air_w, 1.0 if aloft else 0.0, (30.0 if _jumped else 14.0) if airborne else 30.0, delta)
	_rise_w = _ease(_rise_w, clampf(vertical_speed / FootMotor.JUMP_SPEED + 0.3, 0.0, 1.0), 6.0, delta)
	if _air_w <= 0.01:
		return
	if _jumped:
		_add_jump_pose()
		return
	for bone: int in BodyClips.AIR_RISE:
		var pose: Vector3 = BodyClips.AIR_DROP[bone].lerp(BodyClips.AIR_RISE[bone], _rise_w)
		_rot[bone] = _rot[bone].lerp(pose, _air_w)



func _add_jump_pose() -> void:
	if airborne:
		_jump_r = clampf(vertical_speed / FootMotor.JUMP_SPEED, -1.0, 1.0)
	var r := _jump_r
	var push := smoothstep(0.35, 0.85, r)
	var reach := 1.0 - smoothstep(-0.7, 0.0, r)
	var run := _jump_run_w
	for bone: int in BodyClips.JUMP_STAND_TUCK:
		var stand: Vector3 = BodyClips.JUMP_STAND_TUCK[bone].lerp(BodyClips.JUMP_STAND_PUSH[bone], push) \
			.lerp(BodyClips.JUMP_STAND_REACH[bone], reach)
		var side := BodyClips.twin(bone) if _jump_mirror else bone
		var stride: Vector3 = BodyClips.JUMP_RUN_TUCK[side].lerp(BodyClips.JUMP_RUN_PUSH[side], push) \
			.lerp(BodyClips.JUMP_RUN_REACH[side], reach)
		if _jump_mirror:
			stride = Vector3(stride.x, -stride.y, -stride.z)
		# A hop leaves the ground at once and springs out of a crouch in its first moments,
		# so the push-off shows without holding the jump back.
		stand = BodyClips.JUMP_STAND_CROUCH[bone].lerp(stand, smoothstep(CROUCH_HOLD_S, CROUCH_HOLD_S + SPRING_S, _air_s))
		_rot[bone] = _rot[bone].lerp(stand.lerp(stride, run), _air_w)


## Arm bones that swing on a spring through a jump.
const SWUNG: Array[int] = [B.L_UPPER_ARM, B.L_FOREARM, B.R_UPPER_ARM, B.R_FOREARM]
## The spring's natural frequency (rad/s) in a jump, and on the ground where the arms should
## follow the gait almost exactly; critically damped, so it never overshoots into a wobble.
const ARM_SPRING_AIR := 13.0
const ARM_SPRING_GROUND := 60.0


func _swing_arms(delta: float) -> void:
	if _arm_at.is_empty():
		for bone in SWUNG:
			_arm_at.append(_rot[bone])
			_arm_rate.append(Vector3.ZERO)
	var landing := 1.0 - smoothstep(0.0, LAND_S + 0.25, _land_t) if _jumped else 0.0
	var w := lerpf(ARM_SPRING_GROUND, ARM_SPRING_AIR, maxf(_air_w if _jumped else 0.0, landing))
	# Several small steps keep the stiff ground spring stable at any frame rate.
	var steps := ceili(delta * w / 0.5)
	var h := delta / steps
	for i in SWUNG.size():
		var target := _rot[SWUNG[i]]
		for k in steps:
			_arm_rate[i] += (w * w * (target - _arm_at[i]) - 2.0 * w * _arm_rate[i]) * h
			_arm_at[i] += _arm_rate[i] * h
		_rot[SWUNG[i]] = _arm_at[i]


## The knees soak up a landing, deeper the faster the fall.
func _add_landing(delta: float) -> void:
	if _land_t >= LAND_S:
		return
	_land_t += delta
	var e := _land_depth * smoothstep(0.0, 0.05, _land_t) * (1.0 - smoothstep(0.1, LAND_S, _land_t))
	for side in 2:
		_rot[LEGS[side][0]] += Vector3(0.6, 0, 0) * e
		_rot[LEGS[side][1]] += Vector3(-1.1, 0, 0) * e
		_rot[LEGS[side][2]] += Vector3(0.5, 0, 0) * e
		_rot[ARMS[side][0]] += Vector3(0.25, 0, 0) * e
	_rot[B.SPINE] += Vector3(-0.25, 0, 0) * e


## Turns the head (and a little of the neck) toward `look_at_point`, if not behind.
func _add_look(delta: float) -> void:
	var yaw := 0.0
	var pitch := 0.0
	var want := looking and not aim_pose
	if want:
		var d := to_local(look_at_point) - Vector3(0, EYE_HEIGHT, 0)
		yaw = atan2(-d.x, -d.z)
		pitch = clampf(atan2(d.y, Vector2(d.x, d.z).length()), -0.4, 0.4)
		want = absf(yaw) < LOOK_MAX_YAW + 0.6
		yaw = clampf(yaw, -LOOK_MAX_YAW, LOOK_MAX_YAW)
	_look_w = _ease(_look_w, 1.0 if want else 0.0, 4.0, delta)
	if _look_w <= 0.01:
		return
	_rot[B.NECK] = _rot[B.NECK].lerp(Vector3(_rot[B.NECK].x + pitch * 0.3, yaw * 0.35, 0), _look_w)
	_rot[B.HEAD] = _rot[B.HEAD].lerp(Vector3(pitch * 0.7, yaw * 0.65, 0), _look_w)


## Raises the arms into the stance for `held`, tilted to `aim_pitch`; a shot without
## aiming raises only the gun arm.
func _add_aim(delta: float) -> void:
	_raise_s = maxf(_raise_s - delta, 0.0)
	# A long gun is never held in one hand: lowered across the body when not aimed.
	if WeaponSpecs.is_two_handed(_look):
		_blend_arms(BodyClips.CARRY_SHOTGUN, 1.0)
	_aim_w = _ease(_aim_w, 1.0 if aim_pose or _raise_s > 0.0 else 0.0, AIM_EASE, delta)
	if _aim_w <= 0.01:
		return
	var w := _aim_w
	match &"long_gun" if WeaponSpecs.is_two_handed(_look) else _look:
		&"long_gun":
			var p := aim_pitch
			_rot[B.SPINE] = _rot[B.SPINE].lerp(Vector3(p * 0.2, 0, 0), w)
			for bone: int in BodyClips.AIM_SHOTGUN:
				var pose: Vector3 = BodyClips.AIM_SHOTGUN[bone]
				if bone == B.L_UPPER_ARM or bone == B.R_UPPER_ARM:
					pose += Vector3(p * 0.8, 0, 0)
				_rot[bone] = _rot[bone].lerp(pose, w)
		&"pistol", &"sokol", &"vosa":
			var p := aim_pitch
			_rot[B.SPINE] = _rot[B.SPINE].lerp(Vector3(p * 0.2, 0, 0), w)
			_rot[B.CHEST] = _rot[B.CHEST].lerp(Vector3(p * 0.2, 0, 0), w)
			_rot[B.NECK] = _rot[B.NECK].lerp(Vector3(p * 0.15, 0, 0), w)
			_rot[B.HEAD] = _rot[B.HEAD].lerp(Vector3(p * 0.3, 0, 0), w)
			var tilt := Vector3(p * 0.6, 0, 0)
			for bone in BodyClips.ARM_BONES if aim_pose else BodyClips.GUN_ARM_BONES:
				var pose: Vector3 = BodyClips.AIM_PISTOL.get(bone, Vector3.ZERO)
				if bone == B.L_UPPER_ARM or bone == B.R_UPPER_ARM:
					pose += tilt
				_rot[bone] = _rot[bone].lerp(pose, w)
		&"bat", &"crowbar":
			_blend_upper(BodyClips.AIM_BAT, w)
		_:
			_blend_upper(BodyClips.GUARD, w)


func _blend_upper(pose: Dictionary, w: float) -> void:
	for bone: int in BodyClips.UPPER_BONES:
		_rot[bone] = _rot[bone].lerp(pose.get(bone, Vector3.ZERO), w)


func _add_strike(delta: float) -> void:
	if _clip.is_empty():
		return
	_clip_t += delta
	if _clip_t >= _clip.length:
		_clip = {}
		return
	BodyClips.blend_overlay(_clip, _clip_t, _rot)


func _add_guard(delta: float) -> void:
	_guard_w = _ease(_guard_w, 1.0 if _guard else 0.0, GUARD_EASE, delta)
	if _guard_w > 0.01:
		_blend_upper(BodyClips.TOOL_GUARD, _guard_w)


func _add_heavy_hold(delta: float) -> void:
	_heavy_w = _ease(_heavy_w, 1.0 if _heavy_hold else 0.0, HEAVY_EASE if _heavy_hold else GUARD_EASE, delta)
	if _heavy_w > 0.01:
		_blend_upper(BodyClips.HEAVY_WIND, _heavy_w)


func _add_stumble(delta: float) -> void:
	if _broken_t >= GUARD_BREAK_S:
		return
	_broken_t += delta
	var w := _move_weight(_broken_t, GUARD_BREAK_S)
	for bone: int in BodyClips.STUMBLE:
		_rot[bone] = _rot[bone].lerp(BodyClips.STUMBLE[bone], w)


func _add_stagger(delta: float) -> void:
	if _stagger_t >= STAGGER_S:
		return
	_stagger_t += delta
	var w := _move_weight(_stagger_t, STAGGER_S)
	for bone: int in BodyClips.DAZED:
		_rot[bone] = _rot[bone].lerp(BodyClips.DAZED[bone], w)
	var sway := sin(_stagger_t * TAU * STAGGER_HZ) * STAGGER_SWAY * w
	# The body sways one way, the head lolls a beat behind the other.
	_rot[B.SPINE] += Vector3(0, 0, sway)
	_rot[B.CHEST] += Vector3(0, 0, sway * 0.5)
	_rot[B.HEAD] -= Vector3(0, 0, sin((_stagger_t - 0.15) * TAU * STAGGER_HZ) * STAGGER_SWAY * w)


## How much of a move lasting `length` shows at `t`: eased in, held, eased out.
static func _move_weight(t: float, length: float) -> float:
	return smoothstep(0.0, MOVE_IN_S, t) * (1.0 - smoothstep(length - minf(MOVE_OUT_S, length * 0.5), length, t))


func _add_dodge(delta: float) -> void:
	if not is_dodging():
		return
	_dodge_t += delta
	var local := Basis(Vector3.UP, global_rotation.y).inverse() * _dodge_dir
	var side := local.x
	var ahead := -local.z
	var sideways: Dictionary = BodyClips.DODGE_RIGHT if side >= 0.0 else BodyClips.mirrored(BodyClips.DODGE_RIGHT)
	var lengthways: Dictionary = BodyClips.DODGE_AHEAD if ahead >= 0.0 else BodyClips.DODGE_BACK
	var w := _move_weight(_dodge_t, _dodge_len)
	for bone in _rot.size():
		var pose: Vector3 = sideways.get(bone, Vector3.ZERO) * side * side + lengthways.get(bone, Vector3.ZERO) * ahead * ahead
		_rot[bone] = _rot[bone].lerp(pose, w)


func _add_patch(delta: float) -> void:
	if not is_patching():
		return
	_patch_t += delta
	var w := _move_weight(_patch_t, _patch_len)
	# Only the bones the move uses: the legs and hips keep walking under it.
	for bone: int in BodyClips.PATCH:
		_rot[bone] = _rot[bone].lerp(BodyClips.PATCH[bone], w)


## Eating, drinking and bench work move the arms and head only, so the legs keep whatever they
## are doing; a kneel takes the whole body.
func _add_act(delta: float) -> void:
	if action() == &"":
		return
	_act_t += delta
	var w := _move_weight(_act_t, _act_len)
	var pose: Dictionary
	match _act:
		&"eat", &"drink":
			var up: Dictionary = BodyClips.BITE_UP if _act == &"eat" else BodyClips.SIP_UP
			var bite := 0.5 - 0.5 * cos(TAU * _act_t / BITE_S)
			pose = {}
			for bone: int in up:
				pose[bone] = BodyClips.BITE_DOWN.get(bone, Vector3.ZERO).lerp(up[bone], bite)
		&"work":
			var swap := sin(TAU * _act_t / WORK_S) * 0.25
			pose = BodyClips.WORK.duplicate()
			pose[B.L_FOREARM] += Vector3(swap, 0, 0)
			pose[B.R_FOREARM] -= Vector3(swap, 0, 0)
		&"kneel":
			pose = BodyClips.KNEEL_DOWN.duplicate()
			pose[B.R_FOREARM] += Vector3(0.25 * (0.5 - 0.5 * cos(TAU * _act_t / WORK_S)), 0, 0)
			for bone in _rot.size():
				_rot[bone] = _rot[bone].lerp(pose.get(bone, Vector3.ZERO), w)
			return
	for bone: int in pose:
		_rot[bone] = _rot[bone].lerp(pose[bone], w)


## Eases into the seat or onto the bed, or back out of it; a switch from one to the other gets
## up first.
func _add_rest(delta: float) -> void:
	var holding := _rest != &"" and _rest == _rest_shown
	_rest_w = _ease(_rest_w, 1.0 if holding else 0.0, REST_EASE, delta)
	if not holding and _rest_w < 0.01:
		_rest_w = 0.0
		if _rest_shown == &"lie":
			rotation.x = 0.0
			position = Vector3.ZERO
		_rest_shown = _rest
	if _rest_shown == &"":
		return
	var pose: Dictionary = BodyClips.SIT if _rest_shown == &"sit" else BodyClips.LIE_BACK
	for bone in _rot.size():
		_rot[bone] = _rot[bone].lerp(pose.get(bone, Vector3.ZERO), _rest_w)


## Tips the body onto its back by the rest weight, its lowest part on the bed and the hips over
## the body's position.
func _place_lying() -> void:
	var pitch := PI / 2.0 * _rest_w
	rotation.x = pitch
	var tip := Basis(Vector3.RIGHT, pitch)
	var lowest := INF
	for c: Array in CONTACTS:
		var p := tip * (skeleton.get_bone_global_pose(c[0]) * (c[1] as Vector3))
		lowest = minf(lowest, p.y - c[2])
	var hips := tip * skeleton.get_bone_global_pose(B.PELVIS).origin
	# Bone poses are in the skeleton's units; a tall or short body scales them. The bed is in metres.
	position = Basis(Vector3.UP, rotation.y) * (Vector3(0, -lowest, -hips.z) * skeleton.scale.y + Vector3(0, LIE_HEIGHT * _rest_w, 0))


## The gun hand flips up and the shoulders rock back, then settle.
func _add_recoil(delta: float) -> void:
	var r: Dictionary = BodyClips.RECOILS.get(_look, BodyClips.RECOILS[&"pistol"])
	if _shot_t >= r.length:
		return
	_shot_t += delta
	var k := _kick(_shot_t, r.peak)
	var both := WeaponSpecs.is_two_handed(_look) or (aim_pose and held != &"fists")
	for arm: Array in ARMS if both else GUN_ARM:
		_rot[arm[0]] += Vector3(r.arm, 0, 0) * k
		_rot[arm[1]] += Vector3(r.fore, 0, 0) * k
		_rot[arm[2]] += Vector3(r.hand, 0, 0) * k
	_rot[B.CHEST] += Vector3(r.chest, 0, 0) * k
	_rot[B.SPINE] += Vector3(r.spine, 0, 0) * k
	_rot[B.HEAD] += Vector3(0.05, 0, 0) * k


## Snaps away from the blow, the head a beat behind, knees dipping.
func _add_flinch(delta: float) -> void:
	if _flinch_t >= FLINCH_S:
		return
	_flinch_t += delta
	var k := _kick(_flinch_t, 0.07)
	var kh := _kick(_flinch_t, 0.11)
	var back := -_flinch_from.y
	var aside := _flinch_from.x
	_rot[B.SPINE] += Vector3(0.18 * back, 0, 0.12 * aside) * k
	_rot[B.CHEST] += Vector3(0.12 * back, -0.25 * aside, 0.08 * aside) * k
	_rot[B.NECK] += Vector3(0.18 * back, 0, 0.1 * aside) * kh
	_rot[B.HEAD] += Vector3(0.1 * back, -0.15 * aside, 0.12 * aside) * kh
	for side in 2:
		var sign := -1.0 if side == 0 else 1.0
		_rot[ARMS[side][0]] += Vector3(0.2, 0, sign * 0.15) * k
		_rot[ARMS[side][1]] += Vector3(0.35, 0, 0) * k
		_rot[LEGS[side][0]] += Vector3(0.18, 0, 0) * k
		_rot[LEGS[side][1]] += Vector3(-0.35, 0, 0) * k
		_rot[LEGS[side][2]] += Vector3(0.17, 0, 0) * k


## Rises to 1 at `peak` seconds and dies away over about six times that.
static func _kick(t: float, peak: float) -> float:
	var x := t / peak
	return x * exp(1.0 - x)


## The body clip in charge while down: a fall, lying still, or getting up.
func _animate_down(delta: float) -> void:
	var length: float = _down_clip.keys[-1][0]
	if _down_t >= length and not _getting_up:
		return
	_down_t = minf(_down_t + delta, length)
	var pitch := BodyClips.sample_body(_down_clip, _down_t, _down_from, _rot)
	for bone in _rot.size():
		skeleton.set_bone_pose_rotation(bone, Quaternion.from_euler(_rot[bone]))
	skeleton.set_bone_pose_position(B.PELVIS, skeleton.get_bone_rest(B.PELVIS).origin)
	_place_tipped(pitch)
	if _getting_up and _down_t >= length:
		rise()


## Pitches the whole body and sets it down: the lowest part rests on the ground and
## the knees stay where they are, so it tips over them rather than its feet.
func _place_tipped(pitch: float) -> void:
	rotation.x = pitch
	var tip := Basis(Vector3.RIGHT, pitch)
	var lowest := INF
	for c: Array in CONTACTS:
		var p := tip * (skeleton.get_bone_global_pose(c[0]) * (c[1] as Vector3))
		lowest = minf(lowest, p.y - c[2])
	var knees := (skeleton.get_bone_global_pose(B.L_SHIN).origin + skeleton.get_bone_global_pose(B.R_SHIN).origin) / 2.0
	var slide := knees.z - (tip * knees).z
	# Bone poses are in the skeleton's units; a tall or short body scales them.
	position = Basis(Vector3.UP, rotation.y) * Vector3(0, -lowest, slide) * skeleton.scale.y


## Drops (or lifts) the pelvis so the lowest heel or toe sits on y = 0; `w` below 1
## leaves the pelvis partway up, as when the feet are off the ground.
func _ground(w: float, delta: float) -> void:
	var rest := skeleton.get_bone_rest(B.PELVIS).origin
	skeleton.set_bone_pose_position(B.PELVIS, rest)
	if w <= 0.0:
		_lift_rate = 0.0
		_lift = 0.0
		return
	var lowest := INF
	for foot in FEET:
		var pose := skeleton.get_bone_global_pose(foot)
		for p in SOLE:
			lowest = minf(lowest, (pose * p).y)
	var needed := -lowest * w
	# A sole may never sink into the floor, so the pelvis rises at once when one would. When
	# the lowest sole falls away (both feet off the ground in a running stride), the body
	# flies on under gravity instead of dropping with it: pinning the lowest foot to the floor
	# every frame turned each foot-to-foot handover into a jolt.
	# A walk always has a foot down; only a run has a flight phase.
	var flight := smoothstep(GAIT_JOG_SPEED, GAIT_RUN_SPEED, _gait_speed)
	_lift_rate -= STRIDE_GRAVITY * delta
	_lift += _lift_rate * delta
	if _lift <= needed:
		# Leaving the floor at the rate the stance leg was lifting the body carries it into
		# the flight.
		_lift_rate = (needed - _lift_prev_needed) / delta if delta > 0.0 else 0.0
		_lift = needed
	_lift_prev_needed = needed
	# Gravity alone drops the body slower than a walker's heel-to-toe roll does, which left a
	# walk floating; so a walk keeps the plain contact height.
	skeleton.set_bone_pose_position(B.PELVIS, rest + Vector3(0, lerpf(needed, _lift, flight), 0))
	# Bending the legs to the ground under them would undo a seat, a bed or a kneel.
	if ground_mask != 0 and _rest_shown == &"" and action() != &"kneel":
		_plant_feet(w, delta)


## Rays down past each ankle for the ground under it. Physics frames only, where the space may be queried.
func _probe_ground() -> void:
	var space := get_world_3d().direct_space_state
	var floor_y := global_position.y
	for i in FEET.size():
		var ankle := skeleton.global_transform * skeleton.get_bone_global_pose(FEET[i]).origin
		var ray := PhysicsRayQueryParameters3D.create(Vector3(ankle.x, floor_y + FOOT_REACH, ankle.z),
			Vector3(ankle.x, floor_y - FOOT_REACH, ankle.z), ground_mask)
		var hit := space.intersect_ray(ray)
		# Nothing within reach (a foot over a drop): that foot stays level with the other's floor.
		_ground_goal[i] = hit.position.y - floor_y if hit else 0.0
		_ground_normal_goal[i] = hit.normal if hit else Vector3.UP


## Sinks the pelvis to the lower foot's ground, then bends each leg so its sole reaches its own,
## the foot tipped to the slope. `w` fades it all out into the air.
func _plant_feet(w: float, delta: float) -> void:
	var k := 1.0 - exp(-GROUND_EASE * delta)
	for i in FEET.size():
		_foot_ground[i] = lerpf(_foot_ground[i], _ground_goal[i], k)
		_foot_normal[i] = _foot_normal[i].lerp(_ground_normal_goal[i], k).normalized()
	var drop := minf(minf(_foot_ground[0], _foot_ground[1]), 0.0) * w
	var scale := skeleton.scale.y
	skeleton.set_bone_pose_position(B.PELVIS, skeleton.get_bone_pose_position(B.PELVIS) + Vector3(0, drop / scale, 0))
	var to_skeleton := skeleton.global_basis.orthonormalized().inverse()
	for i in FEET.size():
		var normal: Vector3 = (to_skeleton * _foot_normal[i]).normalized()
		# Ground facing sideways or down (a tipped body, an overhang) gives the sole nothing to tilt to.
		# Not Vector3.slerp: near-parallel vectors give it an axis off unit length, and it errors.
		var tilt := Vector3.UP.lerp(normal, w).normalized() if normal.dot(Vector3.UP) > 0.3 else Vector3.UP
		_reach(LEGS[i], (_foot_ground[i] * w - drop) / scale, tilt)


## Two-bone IK: moves the ankle of `leg` (thigh, shin, foot) `up` in skeleton space, the knee bending
## in the plane it already bends in, and turns the sole to face `normal`.
func _reach(leg: Array, up: float, normal: Vector3) -> void:
	var foot: int = leg[2]
	var foot_turn := skeleton.get_bone_global_pose(foot).basis.get_rotation_quaternion()
	var hip := skeleton.get_bone_global_pose(leg[0]).origin
	var knee := skeleton.get_bone_global_pose(leg[1]).origin
	_two_bone(leg, skeleton.get_bone_global_pose(foot).origin + Vector3(0, up, 0), knee - hip)
	var shin_turn := skeleton.get_bone_global_pose(leg[1]).basis.get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(foot, shin_turn.inverse() * Quaternion(Vector3.UP, normal) * foot_turn)


## True for a body with finger bones (every built-in body; a ready-made person may have none).
func has_fingers() -> bool:
	return skeleton.get_bone_count() > BodyParts.Finger.R_THUMB


## Curls the hand on `side` (-1 left, 1 right): 0 open, 1 a closed fist round what it holds. A body
## with no finger bones keeps open hands.
func set_grip(side: int, amount: float) -> void:
	if not has_fingers():
		return
	var s := float(side)
	var fingers: int = BodyParts.Finger.L_FINGERS if side < 0 else BodyParts.Finger.R_FINGERS
	# Fingers curl about the hand's front-back axis, toward the palm (which faces the body's middle).
	skeleton.set_bone_pose_rotation(fingers, Quaternion.from_euler(Vector3(0, 0, -s * 1.35 * amount)))
	skeleton.set_bone_pose_rotation(fingers + 1, Quaternion.from_euler(Vector3(0, 0, -s * 1.45 * amount)))
	# The thumb folds in and back across the fingers.
	skeleton.set_bone_pose_rotation(fingers + 2, Quaternion.from_euler(Vector3(-0.6 * amount, 0, -s * 0.5 * amount)))


## The right hand closes round whatever it holds and both make fists to fight; otherwise they hang loose.
func _close_hands(delta: float) -> void:
	if not has_fingers():
		return
	var fighting := held == &"fists" and (aim_pose or is_striking())
	var goals: Array[float] = [
		1.0 if fighting else GRIP_RELAXED,
		1.0 if held != &"fists" or fighting else GRIP_RELAXED,
	]
	for i in 2:
		if absf(_grip[i] - goals[i]) < 0.001:
			continue
		_grip[i] = goals[i] if absf(_grip[i] - goals[i]) < 0.01 else _ease(_grip[i], goals[i], GRIP_RATE, delta)
		set_grip(-1 if i == 0 else 1, _grip[i])


## Poses the arm on `side` (-1 left, 1 right) so its wrist sits at `wrist` (skeleton space), the hand
## turned to `wrist`'s basis and the elbow bending toward `elbow_toward`. For a held pose drawn by
## someone else (the first-person view model); a body that animates itself overwrites it next frame.
func pose_arm(side: int, wrist: Transform3D, elbow_toward: Vector3) -> void:
	var arm: Array = ARMS[0] if side < 0 else ARMS[1]
	_two_bone(arm, wrist.origin, elbow_toward)
	var forearm_turn := skeleton.get_bone_global_pose(arm[1]).basis.get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(arm[2], forearm_turn.inverse() * wrist.basis.get_rotation_quaternion())


## Turns `chain` (upper, lower, end bone) so the end's origin reaches `target` (skeleton space), or as
## near as the limb's length allows, the middle joint bending toward `pole` (straight: forward, -Z).
func _two_bone(chain: Array, target: Vector3, pole: Vector3) -> void:
	var upper_bone: int = chain[0]
	var lower_bone: int = chain[1]
	var end_bone: int = chain[2]
	var root := skeleton.get_bone_global_pose(upper_bone).origin
	var mid := skeleton.get_bone_global_pose(lower_bone).origin
	var tip := skeleton.get_bone_global_pose(end_bone).origin
	var upper := root.distance_to(mid)
	var lower := mid.distance_to(tip)
	var to := target - root
	var reach := clampf(to.length(), absf(upper - lower) + 0.001, upper + lower - 0.001)
	var dir := to.normalized()
	var bend := pole - dir * pole.dot(dir)
	bend = bend.normalized() if bend.length_squared() > 1e-8 else (Vector3.FORWARD - dir * dir.z).normalized()
	var cos_root := clampf((upper * upper + reach * reach - lower * lower) / (2.0 * upper * reach), -1.0, 1.0)
	var new_mid := root + dir * (cos_root * upper) + bend * (sqrt(1.0 - cos_root * cos_root) * upper)
	_turn_bone(upper_bone, mid - root, new_mid - root)
	mid = skeleton.get_bone_global_pose(lower_bone).origin
	_turn_bone(lower_bone, skeleton.get_bone_global_pose(end_bone).origin - mid, root + dir * reach - mid)


## Turns `bone` in skeleton space by the rotation taking `from` to `to`.
func _turn_bone(bone: int, from: Vector3, to: Vector3) -> void:
	var parent := skeleton.get_bone_parent(bone)
	var parent_turn := skeleton.get_bone_global_pose(parent).basis.get_rotation_quaternion()
	var turn := Quaternion(from.normalized(), to.normalized()) * skeleton.get_bone_global_pose(bone).basis.get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(bone, parent_turn.inverse() * turn)

