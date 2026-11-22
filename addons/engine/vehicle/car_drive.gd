class_name CarDrive
extends RefCounted
## Driver input + current speed -> engine force, brakes, steering and which rear lamps show.
## Arcade rules: one pedal brakes then reverses, steering tightens with speed.

const FOOT_BRAKE := 25.0
const HAND_BRAKE := 60.0
const REVERSE_FACTOR := 0.6
## Below this speed the brake pedal means reverse (and throttle means go).
const CREEP_SPEED := 0.5
const STEER_MAX := 0.55
const STEER_FAST_FRACTION := 0.35
const STEER_FAST_SPEED := 25.0
const STEER_RATE := 3.0


static func steer_limit(speed: float) -> float:
	var t := clampf(absf(speed) / STEER_FAST_SPEED, 0.0, 1.0)
	return STEER_MAX * lerpf(1.0, STEER_FAST_FRACTION, t)


## `steer_input` +1 is left (Godot's positive steering); `forward_speed` is signed.
static func command(spec: Dictionary, throttle: float, brake_input: float, steer_input: float, handbrake: bool, forward_speed: float, current_steer: float, dt: float) -> Dictionary:
	var engine := 0.0
	var foot := 0.0
	if brake_input > 0.0 and forward_speed > CREEP_SPEED:
		foot = FOOT_BRAKE * brake_input
	elif throttle > 0.0 and forward_speed < -CREEP_SPEED:
		foot = FOOT_BRAKE * throttle
	elif brake_input > 0.0:
		if forward_speed > -spec.reverse_speed:
			engine = -brake_input * spec.engine_force * REVERSE_FACTOR
	elif throttle > 0.0 and forward_speed < spec.top_speed:
		engine = throttle * spec.engine_force
	var target := clampf(steer_input, -1.0, 1.0) * steer_limit(forward_speed)
	return {
		engine_force = engine,
		front_brake = foot,
		rear_brake = HAND_BRAKE if handbrake else foot,
		steering = move_toward(current_steer, target, STEER_RATE * dt),
		# Held at a standstill the handbrake stands in for a foot on the brake.
		brake_lamps = foot > 0.0 or (handbrake and absf(forward_speed) < CREEP_SPEED),
		# The pedal means reverse once the car is not rolling forward, even at the speed cap.
		reverse_lamps = brake_input > 0.0 and forward_speed <= CREEP_SPEED,
	}
