class_name FollowCamera
extends Node3D
## Orbit camera: yaw pivot -> pitch pivot -> spring arm -> camera.
## Third person (the default): the spring arm shortens against world geometry so walls never hide the player.
## First person: no arm, the pivot rides the player's eyes.

const TARGET_HEIGHT := 1.6
const ARM_LENGTH := 4.5
const ARM_MARGIN := 0.25
const PITCH_MIN_DEG := -60.0
const PITCH_MAX_DEG := 35.0
const MOUSE_RADIANS_PER_PIXEL := 0.0025
## The right stick pushed all the way turns the view this fast (InputBindings.STICK_ACTIONS).
const STICK_RADIANS_PER_S := 3.0
const FOLLOW_RATE := 12.0
## A target that moves further than this in one physics frame, and SNAP_JUMP times further than in
## the frame before, was teleported: the view jumps with it instead of gliding across the map, and
## the jump does not count as speed. A fast ship moves far every frame and is never snapped.
const SNAP_DISTANCE := 10.0
const SNAP_JUMP := 5.0
const FOV_DEG := 70.0
## Auto-align: after this long without mouse input, ease back behind a moving target.
const ALIGN_IDLE_S := 1.5
const ALIGN_MIN_SPEED := 3.0
const ALIGN_RATE := 2.5

## Speed widens the view, as in the genre: full extra FOV at FAST_SPEED and above.
const SLOW_SPEED := 8.0
const FAST_SPEED := 30.0
const SPEED_FOV_DEG := 12.0
const FOV_RATE := 3.0
## Shake: trauma decays per second; the offset grows with its square so small knocks stay small.
const SHAKE_DECAY := 2.5
const SHAKE_METRES := 0.18
## How fast a punch's sideways nudge and its narrowed view ease back (see punch).
const PUNCH_DECAY := 12.0
const FOV_KICK_DECAY := 10.0

## Over-the-shoulder framing while aiming.
const AIM_HEIGHT := 1.55
const AIM_ARM := 2.2
const AIM_SHOULDER := 0.6

## Locked on, the view's yaw eases toward the target this fast (1/s); pitch stays the player's.
const LOCK_RATE := 8.0
## Chasing a vehicle, the view's yaw eases behind its heading this fast (1/s) and the mouse is left to steer it.
const CHASE_RATE := 4.0

## First person: look nearly straight up and down; aiming zooms in a little instead of moving the view.
const FP_PITCH_MIN_DEG := -85.0
const FP_PITCH_MAX_DEG := 85.0
const FP_AIM_FOV_DEG := 55.0
const FP_AIM_FOV_RATE := 12.0
## The eyes' motion relative to the feet is eased at this rate (1/s), so the stride's head bob and
## sway come through at about a third, while crouching and landing still read.
const FP_EYE_STEADY := 6.0
## Looking down, the view leans out this far (m) at straight down, as a head tips forward over the
## chest; without it the eye looks down into its own collar.
const FP_LEAN_DOWN := 0.22

## Swing behind the target when it moves and the mouse is idle (used for driving).
var auto_align := false
var target_height := TARGET_HEIGHT

var sensitivity := 1.0
var yaw := 0.0:
	set(v):
		yaw = wrapf(v, -PI, PI)
		if yaw_pivot:
			yaw_pivot.rotation.y = yaw
var pitch := deg_to_rad(-15.0):
	set(v):
		var fp := is_first_person()
		pitch = clampf(v, deg_to_rad(FP_PITCH_MIN_DEG if fp else PITCH_MIN_DEG), deg_to_rad(FP_PITCH_MAX_DEG if fp else PITCH_MAX_DEG))
		if _pitch_pivot:
			_pitch_pivot.rotation.x = pitch

var yaw_pivot: Node3D
var camera: Camera3D
var _pitch_pivot: Node3D
var _arm: SpringArm3D
var _target: Node3D
var _idle_s := 0.0
var _last_target_pos := Vector3.ZERO
var _last_step := 0.0
var _trauma := 0.0
var _shake_time := 0.0
var _punch := 0.0
var _fov_kick := 0.0
## The kick taken off camera.fov last frame, added back before easing so it never builds up.
var _fov_kick_shown := 0.0
## Set in first person: whose eyes the view rides.
var _eyes: Player
var _fp_aim := false
## The eyes relative to the feet in the view's yaw frame, eased; INF until the first frame.
var _eye_offset := Vector3.INF
var _lock: Node3D
var _chasing := false
var _chase_excluded: RID


func _init() -> void:
	name = "FollowCamera"
	top_level = true
	yaw_pivot = Node3D.new()
	yaw_pivot.name = "Yaw"
	add_child(yaw_pivot)
	_pitch_pivot = Node3D.new()
	_pitch_pivot.name = "Pitch"
	yaw_pivot.add_child(_pitch_pivot)
	_arm = SpringArm3D.new()
	_arm.name = "Arm"
	_arm.spring_length = ARM_LENGTH
	_arm.collision_mask = Layers.WORLD
	_arm.margin = ARM_MARGIN
	var sphere := SphereShape3D.new()
	sphere.radius = ARM_MARGIN
	_arm.shape = sphere
	_pitch_pivot.add_child(_arm)
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = FOV_DEG
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_arm.add_child(camera)
	yaw = yaw
	pitch = pitch
	# After the body has posed its head this frame, so the view sits where the eyes are drawn.
	process_priority = 100


func follow(target: Node3D) -> void:
	_target = target
	global_position = target.global_position + Vector3.UP * target_height
	_last_target_pos = target.global_position


func set_aim(on: bool) -> void:
	if is_first_person():
		_fp_aim = on
		return
	if on:
		set_profile(AIM_HEIGHT, AIM_ARM)
		_arm.position.x = AIM_SHOULDER
	else:
		set_profile(TARGET_HEIGHT, ARM_LENGTH)
		_arm.position.x = 0.0


## The view from `player`'s eyes. The game switches to third_person() for driving.
func first_person(player: Player) -> void:
	_eyes = player
	_target = player
	_fp_aim = false
	_eye_offset = Vector3.INF
	_arm.spring_length = 0.0
	_arm.position.x = 0.0
	# Placed each drawn frame from the already interpolated eyes; interpolating again would lag a tick.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	player.first_person = true
	pitch = pitch


## Back behind the player (or whatever `follow` is given next), the arm at its on-foot length.
func third_person() -> void:
	stop_chase()
	if _eyes:
		_eyes.first_person = false
	_eyes = null
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
	reset_physics_interpolation()
	set_profile(TARGET_HEIGHT, ARM_LENGTH)
	_arm.position.x = 0.0
	pitch = pitch


func is_first_person() -> bool:
	return _eyes != null


## Camera framing: on foot (TARGET_HEIGHT, ARM_LENGTH) or behind a car.
func set_profile(height: float, arm_length: float) -> void:
	target_height = height
	_arm.spring_length = arm_length


## Keeps the view turned toward `target` (yaw only): the mouse still aims up and down. The game picks
## the target and breaks the lock (range, death); a freed target breaks it on its own.
func lock_on(target: Node3D) -> void:
	_lock = target


func release_lock() -> void:
	_lock = null


func is_locked() -> bool:
	return _lock != null and is_instance_valid(_lock)


## Follows `vehicle` from behind at `height` above it and `arm_length` back, swinging round to its
## heading; the mouse no longer turns the view, so the game can steer with it. The arm passes through
## the vehicle's own body. `stop_chase` (or `third_person`) ends it.
func chase(vehicle: Node3D, height: float, arm_length: float) -> void:
	stop_chase()
	follow(vehicle)
	set_profile(height, arm_length)
	_chasing = true
	if vehicle is CollisionObject3D:
		_chase_excluded = (vehicle as CollisionObject3D).get_rid()
		_arm.add_excluded_object(_chase_excluded)


func stop_chase() -> void:
	if _chase_excluded.is_valid():
		_arm.remove_excluded_object(_chase_excluded)
	_chase_excluded = RID()
	_chasing = false


func is_chasing() -> bool:
	return _chasing


## Knocks the view: 0.2 for a pistol shot, 1.0 for a crash. Adds up to a cap of 1.
func shake(amount: float) -> void:
	_trauma = minf(_trauma + amount, 1.0)


## A landed blow: the view jumps `sideways` metres along the camera's right (negative is left)
## and narrows by `fov_kick_deg`, both easing back. Kicks add up; shake still plays on top.
func punch(sideways: float, fov_kick_deg: float) -> void:
	_punch += sideways
	_fov_kick += fov_kick_deg


## The field of view for a target moving at `speed` m/s.
static func fov_for_speed(speed: float) -> float:
	return FOV_DEG + SPEED_FOV_DEG * clampf((speed - SLOW_SPEED) / (FAST_SPEED - SLOW_SPEED), 0.0, 1.0)


## Mouse motion in pixels: right turns right, down looks down.
func look(relative: Vector2) -> void:
	if _chasing:
		return
	_idle_s = 0.0
	if not is_locked():
		yaw -= relative.x * MOUSE_RADIANS_PER_PIXEL * sensitivity
	pitch -= relative.y * MOUSE_RADIANS_PER_PIXEL * sensitivity


## The right stick, when the game binds the look_* actions (InputBindings.bind_defaults does).
func _stick_look(delta: float) -> void:
	if not InputMap.has_action("look_left"):
		return
	var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if stick != Vector2.ZERO:
		look(stick * STICK_RADIANS_PER_S * delta / MOUSE_RADIANS_PER_PIXEL)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look(event.relative)


func _process(delta: float) -> void:
	_stick_look(delta)
	if not is_first_person():
		return
	var feet := _eyes.get_global_transform_interpolated().origin
	var turn := Basis(Vector3.UP, yaw)
	var raw := turn.inverse() * (_eyes.eye_position() - feet)
	_eye_offset = raw if not _eye_offset.is_finite() else _eye_offset.lerp(raw, 1.0 - exp(-FP_EYE_STEADY * delta))
	var lean := Vector3(0, 0, -FP_LEAN_DOWN * maxf(-sin(pitch), 0.0))
	global_position = feet + turn * (_eye_offset + lean)
	_ease_fov(FP_AIM_FOV_DEG if _fp_aim else FOV_DEG, FP_AIM_FOV_RATE, delta)
	_shake(delta)


func _physics_process(delta: float) -> void:
	_turn_to_lock(delta)
	if _target == null or is_first_person():
		return
	var goal := _target.global_position + Vector3.UP * target_height
	var step := _target.global_position.distance_to(_last_target_pos)
	if step > SNAP_DISTANCE and step > _last_step * SNAP_JUMP:
		follow(_target)
	_last_step = step
	global_position = global_position.lerp(goal, 1.0 - exp(-FOLLOW_RATE * delta))
	var speed := (_target.global_position - _last_target_pos).length() / delta
	_last_target_pos = _target.global_position
	_ease_fov(fov_for_speed(speed), FOV_RATE, delta)
	_shake(delta)
	_idle_s += delta
	if _chasing:
		yaw += angle_difference(yaw, _target.global_rotation.y) * (1.0 - exp(-CHASE_RATE * delta))
	elif auto_align and _idle_s >= ALIGN_IDLE_S and speed > ALIGN_MIN_SPEED:
		var behind := _target.global_rotation.y
		yaw += clampf(angle_difference(yaw, behind), -ALIGN_RATE * delta, ALIGN_RATE * delta)


func _turn_to_lock(delta: float) -> void:
	if _lock == null:
		return
	if not is_instance_valid(_lock):
		_lock = null
		return
	var to := _lock.global_position - global_position
	if Vector2(to.x, to.z).length_squared() < 1e-4:
		return
	yaw += angle_difference(yaw, atan2(-to.x, -to.z)) * (1.0 - exp(-LOCK_RATE * delta))


## Eases the field of view toward `goal`, then takes off what is left of a punch's kick.
func _ease_fov(goal: float, rate: float, delta: float) -> void:
	var base := camera.fov + _fov_kick_shown
	base = lerpf(base, goal, 1.0 - exp(-rate * delta))
	_fov_kick *= exp(-FOV_KICK_DECAY * delta)
	_fov_kick_shown = _fov_kick
	camera.fov = base - _fov_kick


func _shake(delta: float) -> void:
	_trauma = maxf(_trauma - SHAKE_DECAY * delta, 0.0)
	_shake_time += delta
	var k := _trauma * _trauma * SHAKE_METRES
	# Two detuned sines per axis wobble irregularly without a noise texture.
	_punch *= exp(-PUNCH_DECAY * delta)
	camera.h_offset = k * (sin(_shake_time * 37.0) + 0.5 * sin(_shake_time * 61.0)) + _punch
	camera.v_offset = k * (sin(_shake_time * 43.0 + 1.3) + 0.5 * sin(_shake_time * 71.0))
