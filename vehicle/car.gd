class_name Car
extends VehicleBody3D
## A drivable car. Controls come from set_controls(); an empty car holds its
## handbrake. Sudden speed changes beyond what the car could do itself damage it.

## A hit hard enough to do damage, with the sudden change in speed in m/s.
signal crashed(delta_v: float)

const LEFT := -1
const RIGHT := 1
const BURNT := Color("2a2622")
## Tipped past ~72 degrees (on its side or roof) for this long, the car is a wreck.
const TIPPED_UP_Y := 0.3
const TIPPED_WRECK_S := 3.0
## Every Car joins this group, so CarSleeper can find the moving ones wherever a game keeps them.
const GROUP := &"cars"
## A motorbike banks as far as a turn at its speed needs, up to LEAN_MAX, easing at LEAN_RATE.
const LEAN_MAX := 0.75
const LEAN_RATE := 6.0
## A motorbike's physics body is held upright, as its rider balances it, by a spring on its roll (per kg)
## with damping, until it is past BALANCE_LOST radians over: then it falls.
const BALANCE_SPRING := 8.0
const BALANCE_DAMPING := 1.6
const BALANCE_LOST := 1.0
## The drag of a flooded car, sinking to the bed and staying there.
const FLOOD_DAMP := 2.5

var kind: StringName
var spec: Dictionary
var damage := CarDamage.new()
var occupied := false
## Frozen by CarSleeper while it stands empty and still; it unfreezes the car before anything can hit it.
var resting := false
## Taken off the road by Population (hidden, physics off) until it is wanted near the player;
## CarSleeper leaves such a car alone.
var parked := false
## Driven into a water (WaterArea): the engine is dead and the water drags at the car.
var flooded := false
var wheels: Array[VehicleWheel3D] = []
## Set by CarBuilder: the painted body mesh and the smoke emitter at the engine.
var body_mesh: MeshInstance3D
var smoke: CPUParticles3D
## Police light bar boxes (empty on ordinary cars) and whether they flash.
var lights: Array[MeshInstance3D] = []
var siren := false
## Set by CarBuilder: the front doors (left, right), each hinged at its front edge, the lamp
## lenses (a surface per CarParts.Lamp) and the headlight pool on the road ahead.
var doors: Array[MeshInstance3D] = []
var lamps: MeshInstance3D
var pool: MeshInstance3D
## A motorbike's frame, lamps and rider, banked into turns; null on a car.
var lean: Node3D

var _throttle := 0.0
var _brake := 0.0
var _steer := 0.0
var _handbrake := false
var _prev_velocity := Vector3.ZERO
var _tipped_s := 0.0
var _shown_state := CarDamage.State.OK
var _lamp_state := -1
var _door_tweens: Dictionary = {}
## side -> the BodyMesh sitting in that front seat.
var _seated: Dictionary = {}


func _init() -> void:
	add_to_group(GROUP)


func set_controls(throttle: float, brake_input: float, steer_input: float, handbrake: bool) -> void:
	_throttle = clampf(throttle, 0.0, 1.0)
	_brake = clampf(brake_input, 0.0, 1.0)
	_steer = clampf(steer_input, -1.0, 1.0)
	_handbrake = handbrake


## Sets the velocity without it counting as a crash (spawning, tests, scripted pushes).
func launch(velocity: Vector3) -> void:
	if resting:
		resting = false
		freeze = false
	linear_velocity = velocity
	_prev_velocity = velocity


## A 25-damage pistol round costs a car 4 health.
const BULLET_SHARE := 0.16


## While `crashed` is being emitted: the velocity just before the hit.
func velocity_before_hit() -> Vector3:
	return _prev_velocity


func take_damage(amount: float, _from: Node3D) -> void:
	damage.hit(amount * BULLET_SHARE)


## Drowns the engine: nobody can drive the car any more, and the water slows it to a stop.
func flood() -> void:
	flooded = true
	linear_damp = FLOOD_DAMP
	angular_damp = FLOOD_DAMP


func forward_speed() -> float:
	return linear_velocity.dot(-global_basis.z)


func is_wrecked() -> bool:
	return damage.state() == CarDamage.State.WRECKED


## The throttle the driver is holding, 0 when nobody drives.
func throttle_input() -> float:
	return _throttle if occupied and not is_wrecked() else 0.0


## Swings the front door on `side` open and shut again, as someone gets in or out, with
## the click of the handle and the slam.
func swing_door(side: int) -> void:
	if doors.is_empty():
		return
	var door := doors[0 if side == LEFT else 1]
	if _door_tweens.has(side):
		(_door_tweens[side] as Tween).kill()
	var tween := create_tween()
	Sfx.at(&"door_open", door.global_position)
	tween.tween_property(door, "rotation:y", side * CarBuilder.DOOR_OPEN, 0.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_interval(0.4)
	tween.tween_property(door, "rotation:y", 0.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(func() -> void: Sfx.at(&"door_close", door.global_position))
	_door_tweens[side] = tween


## Sits `body` in the front seat on `side`, replacing whoever sat there: the driver's hands
## on the wheel, a passenger's in their lap. Its walk cycle stops; the pose is fixed.
func seat(body: BodyMesh, side: int) -> void:
	unseat(side)
	(lean if lean else self).add_child(body)
	# After add_child: entering the tree switches _process back on.
	body.set_process(false)
	if lean:
		CarPose.ride(body)
	elif side == LEFT:
		CarPose.sit_driver(body)
	else:
		CarPose.sit_passenger(body)
	var sk := body.skeleton
	var hips: float = sk.get_bone_rest(sk.find_bone("Pelvis")).origin.y
	body.position = CarParts.seat_point(kind, side) - Vector3(0, hips, 0)
	_seated[side] = body


## Steering input (-1 to 1, left positive) that turns the nose toward map point `aim`.
func steer_to(aim: Vector2) -> float:
	var fwd := -global_basis.z
	var to := Vector3(aim.x, 0, aim.y) - global_position
	# Vector2.angle_to is clockwise-positive in map XZ; Godot's left steer is positive.
	return clampf(-Vector2(fwd.x, fwd.z).angle_to(Vector2(to.x, to.z)) * 2.0, -1.0, 1.0)


## Throttle (x) and brake (y) that hold `want` m/s, with a little slack either way.
func pedals_for(want: float) -> Vector2:
	var speed := forward_speed()
	return Vector2(1.0 if speed < want - 0.5 else 0.0, 1.0 if speed > want + 1.0 and speed > 0.3 else 0.0)


## Frees whoever sits in the front seat on `side`, if anyone.
func unseat(side: int) -> void:
	var body: Variant = _seated.get(side)
	_seated.erase(side)
	if is_instance_valid(body):
		(body as BodyMesh).queue_free()


## The BodyMesh in the front seat on `side`, or null.
func seated(side: int) -> BodyMesh:
	var body: Variant = _seated.get(side)
	return body as BodyMesh if is_instance_valid(body) else null


## Where a person stands to get in on `side` (LEFT or RIGHT), in world space.
func door_point(side: int) -> Vector3:
	var local := Vector3(side * (spec.body.x / 2.0 + 0.5), 0.0, spec.cabin_offset - 0.3)
	return global_transform * local


const SIREN_HALF_PERIOD := 0.25

var _siren_s := 0.0


func _process(delta: float) -> void:
	if lean:
		_bank(delta)
	if lights.is_empty():
		return
	_siren_s = fmod(_siren_s + delta, SIREN_HALF_PERIOD * 2.0) if siren else 0.0
	var first := _siren_s < SIREN_HALF_PERIOD
	lights[0].visible = siren and first
	lights[1].visible = siren and not first


## Leans a motorbike's frame and wheels into the turn its steering and speed make, as a rider
## would to balance it (tan lean = v^2 / (g r), with r from the wheelbase and the steer angle).
func _bank(delta: float) -> void:
	var v := forward_speed()
	var goal := clampf(atan(v * v * tan(steering) / (spec.wheelbase * 9.8)), -LEAN_MAX, LEAN_MAX)
	var angle := lerpf(lean.rotation.z, goal, 1.0 - exp(-LEAN_RATE * delta))
	lean.rotation.z = angle
	for w in wheels:
		var mesh := w.get_node_or_null("Wheel") as Node3D
		if mesh:
			mesh.rotation.z = angle
			# Turned round its hub, the tyre would lift off the road: keep its foot where it was.
			mesh.position.x = spec.track / 2.0 - CarParts.TYRE_RADIUS * sin(angle)


func _balance() -> void:
	var fwd := -global_basis.z
	var roll := global_basis.y.signed_angle_to(Vector3.UP, fwd)
	if absf(roll) > BALANCE_LOST:
		return
	apply_torque(fwd * mass * (roll * BALANCE_SPRING - angular_velocity.dot(fwd) * BALANCE_DAMPING))


func _physics_process(delta: float) -> void:
	# A parked car standing upright has nothing to steer or track; only a bullet can change it.
	if sleeping and not occupied and global_basis.y.y >= TIPPED_UP_Y:
		_prev_velocity = Vector3.ZERO
		_show_state()
		return
	_track_damage(delta)
	if lean:
		_balance()
	var driving := occupied and not is_wrecked() and not flooded
	var cmd := CarDrive.command(
		spec,
		_throttle if driving else 0.0,
		_brake if driving else 0.0,
		_steer if driving else 0.0,
		_handbrake or not driving,
		forward_speed(), steering, delta)
	# VehicleBody3D pushes toward +Z; the game's forward is -Z like every other node.
	engine_force = -cmd.engine_force
	steering = cmd.steering
	for w in wheels:
		w.brake = cmd.front_brake if w.use_as_steering else cmd.rear_brake
	_show_lamps(driving, driving and cmd.brake_lamps, driving and cmd.reverse_lamps)
	_show_state()


## Lamps burn while someone drives: head and tail lamps (and the pool on the road) after
## dark, brake and reversing lamps whenever they are on.
func _show_lamps(on: bool, braking: bool, reversing: bool) -> void:
	var night := NightLights.level() > 0.0
	var state := int(on) | int(braking) << 1 | int(reversing) << 2 | int(night) << 3
	if state == _lamp_state:
		return
	_lamp_state = state
	var dark := CarParts.Look.DARK
	var lit := CarParts.Look.LIT
	lamps.set_surface_override_material(CarParts.Lamp.HEAD, CarParts.lens(CarParts.Lamp.HEAD, lit if on else dark))
	var tail := CarParts.Look.BRAKE if braking else (lit if on else dark)
	lamps.set_surface_override_material(CarParts.Lamp.TAIL, CarParts.lens(CarParts.Lamp.TAIL, tail))
	lamps.set_surface_override_material(CarParts.Lamp.REVERSE, CarParts.lens(CarParts.Lamp.REVERSE, lit if reversing else dark))
	pool.visible = on and night


func _track_damage(delta: float) -> void:
	# Engine and brakes change speed by well under 1 m/s per tick; anything sharper is a hit.
	var delta_v := (linear_velocity - _prev_velocity).length()
	damage.impact(delta_v)
	if delta_v > CarDamage.THRESHOLD:
		crashed.emit(delta_v)
	_prev_velocity = linear_velocity
	if global_basis.y.y < TIPPED_UP_Y and linear_velocity.length() < 2.0:
		_tipped_s += delta
		if _tipped_s >= TIPPED_WRECK_S:
			damage.wreck()
	else:
		_tipped_s = 0.0


func _show_state() -> void:
	var state := damage.state()
	if state == _shown_state:
		return
	_shown_state = state
	smoke.emitting = state != CarDamage.State.OK
	if state == CarDamage.State.WRECKED:
		smoke.color = Color("1e1e1e")
		# The body's surface has no material of its own; an override on the whole instance makes the
		# renderer error when the wreck is freed.
		body_mesh.set_surface_override_material(0, MeshKit.flat(BURNT))
		for door in doors:
			door.set_surface_override_material(CarParts.DoorSurface.PAINT, MeshKit.flat(BURNT))
