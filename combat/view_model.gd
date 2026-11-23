class_name ViewModel
extends Node3D
## The weapon in hand as seen in first person: drawn close to the eye, at the hip or on the sights,
## bobbing with the stride, kicking on a shot and swinging on a blow. Lives under the camera; the
## body's own copy of the weapon then only casts the shadow.

## Drawn at half size and half distance: it looks the same and pokes into walls half as far.
const SIZE := 0.5
static var HIP := Transform3D(Basis.from_euler(Vector3(0.04, 0.06, 0.0)), Vector3(0.11, -0.11, -0.2))
const SIGHTS := Transform3D(Basis(), Vector3(0.0, -0.05, -0.28))
## Blades, clubs and bottles are held up beside the view, ready to swing.
static var READY := Transform3D(Basis.from_euler(Vector3(0.9, 0.35, -0.2)), Vector3(0.13, -0.13, -0.2))
const AIM_RATE := 14.0
const BOB_M := 0.012
## Steps per second at a run; the bob's rate follows speed.
const BOB_HZ := 1.6
const KICK_BACK_M := 0.03
const KICK_UP := 0.12
const KICK_DECAY := 14.0
const SWING_S := 0.35
const SWING_TURN := 1.6

## What is drawn, &"" before the first `show_weapon`.
var weapon: StringName = &""
var aiming := false
## How fast the player moves, m/s, for the bob.
var speed := 0.0

var _mesh: Node3D
var _ready_pose := false
var _aim_w := 0.0
var _kick := 0.0
var _swing_s := 0.0
var _bob_t := 0.0


func _init() -> void:
	name = "ViewModel"


func show_weapon(id: StringName) -> void:
	if _mesh:
		_mesh.queue_free()
	weapon = id
	_mesh = WeaponMeshes.held(id)
	_ready_pose = WeaponSpecs.get_spec(id).kind != &"hitscan"
	_swing_s = 0.0
	_kick = 0.0
	if _mesh == null:
		return
	_mesh.scale = Vector3.ONE * SIZE
	for g: GeometryInstance3D in _mesh.find_children("*", "GeometryInstance3D", true, false):
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)


## A gunshot's kick: back and up, springing home.
func kick() -> void:
	_kick = 1.0


## A melee blow or a throw: the held thing sweeps down across the view.
func swing() -> void:
	_swing_s = SWING_S


func _process(delta: float) -> void:
	_aim_w = lerpf(_aim_w, 1.0 if aiming and not _ready_pose else 0.0, 1.0 - exp(-AIM_RATE * delta))
	var pose := (READY if _ready_pose else HIP).interpolate_with(SIGHTS, _aim_w)
	var stride := clampf(speed / FootMotor.RUN_SPEED, 0.0, 1.5)
	_bob_t = fmod(_bob_t + delta * TAU * BOB_HZ * stride, TAU)
	var bob := Vector3(sin(_bob_t), -absf(cos(_bob_t)), 0.0) * BOB_M * minf(stride, 1.0) * (1.0 - 0.7 * _aim_w)
	_kick *= exp(-KICK_DECAY * delta)
	var turn := Basis(Vector3.RIGHT, _kick * KICK_UP)
	if _swing_s > 0.0:
		_swing_s = maxf(_swing_s - delta, 0.0)
		var arc := sin((1.0 - _swing_s / SWING_S) * PI)
		turn = Basis(Vector3(1, 0.4, 0).normalized(), -arc * SWING_TURN) * turn
	transform = Transform3D(pose.basis * turn, pose.origin + bob + Vector3(0, 0, _kick * KICK_BACK_M))
