class_name FootMotor
extends RefCounted
## On-foot velocity math in metres and seconds, tuned arcade rather than realistic.

enum Gait { WALK, RUN, SPRINT }

const GRAVITY := 19.6
const WALK_SPEED := 1.8
const RUN_SPEED := 4.6
const SPRINT_SPEED := 7.2
## Speeding up and slowing down take a moment (about 0.3 s to a run), so a start or a stop has weight.
const ACCEL := 16.0
const DECEL := 22.0
## How fast the direction of travel swings round (radians per second): a turn is an arc, not a snap.
const TURN_RATE := 8.0
## Reversing sharper than this brakes first and pivots once nearly stopped, instead of spinning at speed.
const PIVOT_ANGLE := 2.4
## Below this (m/s) a person steps off straight in the new direction.
const PIVOT_SPEED := 1.0
const AIR_CONTROL := 0.3
## Clears about 0.6 m and is in the air half a second: a fit person's jump, a little generous.
const JUMP_SPEED := 4.8


static func speed(gait: int) -> float:
	match gait:
		Gait.WALK: return WALK_SPEED
		Gait.SPRINT: return SPRINT_SPEED
	return RUN_SPEED


## Next velocity. `wish_dir` is horizontal, length 0..1 (0 for no input).
static func step(vel: Vector3, wish_dir: Vector3, gait: int, on_floor: bool, jump: bool, dt: float) -> Vector3:
	var flat := planar(Vector3(vel.x, 0, vel.z), wish_dir, speed(gait), 1.0 if on_floor else AIR_CONTROL, dt)
	var y := vel.y
	if jump and on_floor:
		y = JUMP_SPEED
	y -= GRAVITY * dt
	return Vector3(flat.x, y, flat.z)


## Next horizontal velocity toward `wish_dir` * `top_speed`; `control` scales every rate (air
## control). Shared by every game's walkers so they all carry the same weight.
static func planar(flat: Vector3, wish_dir: Vector3, top_speed: float, control: float, dt: float) -> Vector3:
	var target := wish_dir.length() * top_speed
	if target == 0.0:
		return flat.move_toward(Vector3.ZERO, DECEL * control * dt)
	var want := wish_dir.normalized()
	var speed_now := flat.length()
	if speed_now < PIVOT_SPEED:
		return want * move_toward(speed_now, target, ACCEL * control * dt)
	var heading := flat / speed_now
	var angle := heading.signed_angle_to(want, Vector3.UP)
	if absf(angle) > PIVOT_ANGLE:
		return heading * move_toward(speed_now, 0.0, DECEL * control * dt)
	var turn := TURN_RATE * control * dt
	heading = heading.rotated(Vector3.UP, clampf(angle, -turn, turn))
	var rate := ACCEL if target > speed_now else DECEL
	return heading * move_toward(speed_now, target, rate * control * dt)
