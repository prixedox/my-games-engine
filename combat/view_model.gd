class_name ViewModel
extends Node3D
## The weapon in hand as seen in first person: drawn close to the eye, at the hip or on the sights,
## bobbing with the stride, kicking on a shot and swinging on a blow, held by the player's own arms.
## Lives under the camera; the body's own copy of the weapon then only casts the shadow.
##
## The arms are a second copy of the player's body (same skin, sleeves, MakeHuman person), drawn at the
## weapon's half size with the eyes at the camera, head and legs collapsed and the torso below the view.
## Each hand is set on the weapon by two-bone IK every frame.

## Drawn at half size and half distance: it looks the same and pokes into walls half as far.
const SIZE := 0.5
static var HIP := Transform3D(Basis.from_euler(Vector3(0.04, 0.06, 0.0)), Vector3(0.11, -0.11, -0.2))
## A long gun sits nearer the middle, where the left hand reaches its fore-end.
static var HIP_LONG := Transform3D(Basis.from_euler(Vector3(0.04, 0.04, 0.0)), Vector3(0.07, -0.1, -0.17))
const SIGHTS := Transform3D(Basis(), Vector3(0.0, -0.05, -0.28))
## Blades, clubs and bottles are held up beside the view, ready to swing.
static var READY := Transform3D(Basis.from_euler(Vector3(0.9, 0.35, -0.2)), Vector3(0.13, -0.13, -0.2))
## Bare fists: up in a guard either side of the view (right; the left mirrors it).
const GUARD := Vector3(0.085, -0.08, -0.2)
const PUNCH_REACH := 0.12
const AIM_RATE := 14.0
const BOB_M := 0.012
## Steps per second at a run; the bob's rate follows speed.
const BOB_HZ := 1.6
const KICK_BACK_M := 0.03
const KICK_UP := 0.12
const KICK_DECAY := 14.0
const SWING_S := 0.35
const SWING_TURN := 1.6
## How the right hand holds a weapon mesh: the hand-to-mesh offset Arsenal uses on the body (grip in
## the palm, barrel along the fingers), at full size.
static var MESH_IN_HAND := Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(0, -0.07, 0))
## Where the left hand goes, in the weapon mesh's own space (full size): under the fore-end of a long
## gun, round the right hand on a pistol, above it on a club's handle.
const SUPPORT := {&"long": Vector3(0, -0.02, -0.2), &"pistol": Vector3(-0.035, -0.05, 0.01), &"club": Vector3(0, 0, -0.1)}
## How far the left hand closes: round the fore-end, round the other hand, round a club's handle.
const SUPPORT_GRIP := {&"long": 0.8, &"pistol": 0.7, &"club": 1.0}
## A free hand drops out of view, beside the hip.
const LOWERED := Vector3(-0.2, -0.5, 0.0)
## The shoulders sit a little ahead of the eye, as a body leans into a weapon held up, and further on
## the sights; that is what lets the (half-size) arms reach a long gun's fore-end there.
const ARMS_FORWARD := 0.05
const ARMS_FORWARD_AIM := 0.14

## What is drawn, &"" before the first `show_weapon`.
var weapon: StringName = &""
var aiming := false
## How fast the player moves, m/s, for the bob.
var speed := 0.0

var _gun := Node3D.new()
var _mesh: Node3D
var _arms: BodyMesh
var _ready_pose := false
var _support: StringName = &""
var _aim_w := 0.0
var _kick := 0.0
var _swing_s := 0.0
var _bob_t := 0.0


func _init() -> void:
	name = "ViewModel"
	_gun.name = "Gun"
	add_child(_gun)


## Gives the view the arms of the body built from `seed` (BodyMesh.build): the player's own.
func dress(seed: int) -> void:
	if _arms:
		_arms.queue_free()
	_arms = BodyMesh.build(seed)
	_arms.name = "Arms"
	add_child(_arms)
	# Posed here, never animated by itself.
	_arms.set_process(false)
	_arms.set_physics_process(false)
	var sk := _arms.skeleton
	# The neck takes the head with it; the thighs take the legs.
	for bone: int in [BodyParts.Bone.NECK, BodyParts.Bone.L_THIGH, BodyParts.Bone.R_THIGH]:
		sk.set_bone_pose_scale(bone, Vector3.ONE * BodyMesh.HIDDEN_HEAD_SCALE)
	for g: GeometryInstance3D in _arms.find_children("*", "GeometryInstance3D", true, false):
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arms.scale = Vector3.ONE * SIZE


func show_weapon(id: StringName) -> void:
	if _mesh:
		_mesh.queue_free()
	weapon = id
	_mesh = WeaponMeshes.held(id)
	var spec := WeaponSpecs.get_spec(id)
	_ready_pose = spec.kind != &"hitscan"
	_support = _support_for(WeaponSpecs.look_of(id), spec)
	_swing_s = 0.0
	_kick = 0.0
	if _mesh == null:
		return
	_mesh.scale = Vector3.ONE * SIZE
	for g: GeometryInstance3D in _mesh.find_children("*", "GeometryInstance3D", true, false):
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gun.add_child(_mesh)


## A gunshot's kick: back and up, springing home.
func kick() -> void:
	_kick = 1.0


## A melee blow or a throw: the held thing sweeps down across the view, or a fist punches out.
func swing() -> void:
	_swing_s = SWING_S


## The pose of the weapon, in the view's space.
func gun_transform() -> Transform3D:
	return _gun.transform


static func _support_for(id: StringName, spec: Dictionary) -> StringName:
	if spec.kind == &"hitscan":
		return &"long" if WeaponSpecs.is_two_handed(id) else &"pistol"
	if id in [&"bat", &"crowbar"]:
		return &"club"
	return &""


func _process(delta: float) -> void:
	_aim_w = lerpf(_aim_w, 1.0 if aiming and not _ready_pose else 0.0, 1.0 - exp(-AIM_RATE * delta))
	var hip := READY if _ready_pose else (HIP_LONG if _support == &"long" else HIP)
	var pose := hip.interpolate_with(SIGHTS, _aim_w)
	var stride := clampf(speed / FootMotor.RUN_SPEED, 0.0, 1.5)
	_bob_t = fmod(_bob_t + delta * TAU * BOB_HZ * stride, TAU)
	var bob := Vector3(sin(_bob_t), -absf(cos(_bob_t)), 0.0) * BOB_M * minf(stride, 1.0) * (1.0 - 0.7 * _aim_w)
	_kick *= exp(-KICK_DECAY * delta)
	var turn := Basis(Vector3.RIGHT, _kick * KICK_UP)
	var arc := 0.0
	if _swing_s > 0.0:
		_swing_s = maxf(_swing_s - delta, 0.0)
		arc = sin((1.0 - _swing_s / SWING_S) * PI)
		turn = Basis(Vector3(1, 0.4, 0).normalized(), -arc * SWING_TURN) * turn
	_gun.transform = Transform3D(pose.basis * turn, pose.origin + bob + Vector3(0, 0, _kick * KICK_BACK_M))
	if _arms and is_inside_tree():
		var lean := lerpf(ARMS_FORWARD, ARMS_FORWARD_AIM, _aim_w)
		_arms.position = -BodyMesh.EYE_REST * _arms.skeleton.scale.y * SIZE + Vector3(0, 0, -lean)
		_hold(bob, arc)


## Sets both hands: on the weapon, up in a guard for bare fists, or the free one lowered out of view.
func _hold(bob: Vector3, arc: float) -> void:
	var to_arms := _arms.skeleton.global_transform.affine_inverse()
	# Elbows hang down and out, a little back.
	var out := Vector3(0.6, -1.0, 0.3)
	if _mesh == null:
		for side: int in [-1, 1]:
			_arms.set_grip(side, 1.0)
			var punch := PUNCH_REACH * arc if side == 1 else 0.0
			var fist := global_transform * (Vector3(GUARD.x * side, GUARD.y, GUARD.z - punch) + bob)
			# A boxer's guard: fingers (the hand's -Y) up and tipped a little away.
			var at := Transform3D(global_basis.orthonormalized() * Basis(Vector3.RIGHT, PI - 0.4), fist)
			_arms.pose_arm(side, to_arms * at, Vector3(out.x * side, out.y, out.z))
		return
	var mesh_at := _mesh.global_transform
	var grip := mesh_at * MESH_IN_HAND.affine_inverse()
	_arms.pose_arm(1, to_arms * grip, out)
	_arms.set_grip(1, 1.0)
	_arms.set_grip(-1, SUPPORT_GRIP.get(_support, BodyMesh.GRIP_RELAXED))
	var left: Transform3D
	if _support == &"":
		left = Transform3D(grip.basis, global_transform * LOWERED)
	else:
		left = mesh_at * Transform3D(Basis(), SUPPORT[_support]) * MESH_IN_HAND.affine_inverse()
	_arms.pose_arm(-1, to_arms * left, Vector3(-out.x, out.y, out.z))
