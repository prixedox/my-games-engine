class_name Player
extends CharacterBody3D

signal died
## The player on foot. Movement is relative to `camera_yaw_source`'s yaw.

const HEIGHT := 1.8
const RADIUS := 0.35
## The bare capsule only rides over edges up to about 0.12 m (contact normal
## under floor_max_angle); anything taller up to this needs an explicit lift.
const STEP_HEIGHT := 0.35
const TURN_RATE := 12.0
## The player's look; a car seats a body built from it while the player drives.
const BODY_SEED := 0
## Lying in the road after diving out of a moving car, before getting up.
const TUMBLE_DOWN_S := 1.0
## Off the floor but not rising or falling faster than this (m/s) for WEDGED_S: wedged on geometry,
## so the body stands instead of holding its falling pose. Longer than a jump's apex.
const WEDGED_SPEED := 0.3
const WEDGED_S := 0.25

@export var camera_yaw_source: Node3D
var health := Health.new()

## Seen from its own eyes: the body always faces the view, so moves sideways and back are
## strafes, and its head is hidden from the camera inside it. Others still see the whole body.
var first_person := false:
	set(v):
		first_person = v
		_body.head_hidden = v
		_body.aim_pose = _aiming and not v

## Faces the view and strafes, as in first person, while seen from behind: a lock-on.
var strafing := false

var _input_enabled := true
var _driving := false
var _aiming := false
var _body: BodyMesh
var _shape: CollisionShape3D
## Seconds left on the ground and then getting up after a tumble; no control meanwhile.
var _tumble_s := 0.0
var _still_in_air_s := 0.0


func _init() -> void:
	name = "Player"
	collision_layer = Layers.BODIES
	collision_mask = Layers.WORLD | Layers.VEHICLES
	floor_snap_length = 0.3
	floor_max_angle = deg_to_rad(50.0)
	var shape := CollisionShape3D.new()
	_shape = shape
	var capsule := CapsuleShape3D.new()
	capsule.height = HEIGHT
	capsule.radius = RADIUS
	shape.shape = capsule
	shape.position.y = HEIGHT / 2.0
	add_child(shape)
	_body = BodyMesh.build(BODY_SEED)
	# The player's own steps are the ones to hear.
	_body.step_db = 0.0
	_body.ground_mask = Layers.WORLD
	add_child(_body)


func take_damage(amount: float, from: Node3D) -> void:
	if health.is_dead():
		return
	health.damage(amount)
	if health.is_dead():
		set_input_enabled(false)
		_body.fall()
		died.emit()
	else:
		_body.flinch(from.global_position if from else _body.global_position - _body.global_basis.z)


## Back on their feet at `pos`, healed, with no armour and nothing in motion.
func respawn_at(pos: Vector3) -> void:
	health.reset()
	_tumble_s = 0.0
	_body.rise()
	velocity = Vector3.ZERO
	teleport(pos)
	set_input_enabled(true)


## Moves the player without sweeping through what lies between: Godot treats a set
## position as a very fast move and the capsule would shove any car in the way.
func teleport(pos: Vector3) -> void:
	_shape.disabled = true
	global_position = pos
	reset_physics_interpolation()
	await get_tree().physics_frame
	await get_tree().physics_frame
	_shape.disabled = _driving


## Thrown to the ground sliding at `slide` (m/s), then back up after a moment.
func tumble(slide: Vector3) -> void:
	if health.is_dead():
		return
	velocity = slide
	_body.fall()
	_tumble_s = TUMBLE_DOWN_S + BodyMesh.GET_UP_S


func is_tumbling() -> bool:
	return _tumble_s > 0.0


func set_input_enabled(on: bool) -> void:
	_input_enabled = on


## While driving the player is a hidden passenger: no collision, no physics of its own.
func is_driving() -> bool:
	return _driving


## Aiming turns the body to face where the camera looks and raises the gun arm.
func set_aiming(on: bool) -> void:
	_aiming = on
	# In first person the view model holds the weapon up; raised arms would fill the view beneath it.
	_body.aim_pose = on and not first_person


## What the right hand holds, for the stance when aiming.
func set_held(weapon: StringName) -> void:
	_body.held = weapon


## How far up (radians) the arms point while aiming.
func set_aim_pitch(radians: float) -> void:
	_body.aim_pitch = radians


## Plays the swing or punch for a melee `weapon`.
func strike(weapon: StringName) -> void:
	_body.strike(weapon)


## Plays the kick of a gunshot.
func shot() -> void:
	_body.shot()


## Plays reloading `weapon` by hand.
func reload_motion(weapon: StringName) -> void:
	_body.reload(weapon)


## The way the body faces, flat.
func facing() -> Vector3:
	return -_body.global_basis.z


## Where a first-person camera sits: between the eyes, moving with the head.
func eye_position() -> Vector3:
	return _body.eye_position()


## Where the gun's barrel is, turned with the body.
const MUZZLE_OFFSET := Vector3(0.3, 1.4, -0.3)
const CHEST := Vector3(0, 1.4, 0)


func muzzle() -> Vector3:
	return global_position + _body.global_basis * MUZZLE_OFFSET


func chest() -> Vector3:
	return global_position + CHEST


func right_hand() -> Node3D:
	return _body.right_hand()


func set_driving(on: bool) -> void:
	_driving = on
	visible = not on
	# Getting out, the shape comes back once teleport() has placed the player.
	if on:
		_shape.disabled = true
	set_input_enabled(not on)
	set_physics_process(not on)
	velocity = Vector3.ZERO


func _physics_process(delta: float) -> void:
	if _tumble_s > 0.0:
		_tumble_s -= delta
		if _tumble_s <= BodyMesh.GET_UP_S and _tumble_s + delta > BodyMesh.GET_UP_S and not health.is_dead():
			_body.get_up()
	var wish := _wish_dir()
	var gait := FootMotor.Gait.RUN
	if _input_enabled and Input.is_action_pressed("sprint"):
		gait = FootMotor.Gait.SPRINT
	elif _input_enabled and Input.is_action_pressed("walk"):
		gait = FootMotor.Gait.WALK
	var jump := _input_enabled and not is_tumbling() and Input.is_action_just_pressed("jump")
	velocity = FootMotor.step(velocity, wish, gait, is_on_floor(), jump, delta)
	StepUp.apply(self, delta, RADIUS, STEP_HEIGHT)
	move_and_slide()
	var flat := Vector3(velocity.x, 0, velocity.z)
	_body.set_speed(flat.length() if is_on_floor() else 0.0)
	var still := absf(get_real_velocity().y) < WEDGED_SPEED
	_still_in_air_s = _still_in_air_s + delta if still and not is_on_floor() else 0.0
	_body.airborne = not is_on_floor() and _still_in_air_s < WEDGED_S
	_body.vertical_speed = velocity.y
	if (_aiming or first_person or strafing) and camera_yaw_source:
		_body.rotation.y = camera_yaw_source.global_rotation.y
	elif wish != Vector3.ZERO:
		# Face where the body is going, not where the stick points: a reversal plants, then turns.
		var go := flat if flat.length() >= FootMotor.PIVOT_SPEED else wish
		_body.rotation.y = lerp_angle(_body.rotation.y, atan2(-go.x, -go.z), 1.0 - exp(-TURN_RATE * delta))


func _wish_dir() -> Vector3:
	if not _input_enabled or is_tumbling():
		return Vector3.ZERO
	var v := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var yaw := camera_yaw_source.global_rotation.y if camera_yaw_source else 0.0
	var dir := Vector3(v.x, 0, v.y).rotated(Vector3.UP, yaw)
	return dir.normalized() if dir.length() > 1.0 else dir


