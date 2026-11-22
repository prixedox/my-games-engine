class_name FootMotor
extends RefCounted
## On-foot velocity math in metres and seconds, tuned arcade rather than realistic.

enum Gait { WALK, RUN, SPRINT }

const GRAVITY := 19.6
const WALK_SPEED := 1.8
const RUN_SPEED := 4.6
const SPRINT_SPEED := 7.2
const ACCEL := 30.0
const DECEL := 40.0
const AIR_CONTROL := 0.3
const JUMP_SPEED := 6.0


static func speed(gait: int) -> float:
	match gait:
		Gait.WALK: return WALK_SPEED
		Gait.SPRINT: return SPRINT_SPEED
	return RUN_SPEED


## Next velocity. `wish_dir` is horizontal and unit length, or zero for no input.
static func step(vel: Vector3, wish_dir: Vector3, gait: int, on_floor: bool, jump: bool, dt: float) -> Vector3:
	var flat := Vector3(vel.x, 0, vel.z)
	var target := wish_dir * speed(gait)
	var rate := ACCEL if wish_dir != Vector3.ZERO else DECEL
	if not on_floor:
		rate *= AIR_CONTROL
	flat = flat.move_toward(target, rate * dt)
	var y := vel.y
	if jump and on_floor:
		y = JUMP_SPEED
	y -= GRAVITY * dt
	return Vector3(flat.x, y, flat.z)
