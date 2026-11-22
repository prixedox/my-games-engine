class_name CarDamage
extends RefCounted
## Car health from impacts: bumps are free, hard hits cost, zero is a wreck.

enum State { OK, SMOKING, WRECKED }

const THRESHOLD := 4.0
const SCALE := 6.0
const SMOKE_BELOW := 40.0

var health := 100.0


## `delta_v` is the sudden change in speed in m/s.
func impact(delta_v: float) -> void:
	if delta_v > THRESHOLD:
		health = maxf(health - (delta_v - THRESHOLD) * SCALE, 0.0)


func state() -> State:
	if health <= 0.0:
		return State.WRECKED
	if health < SMOKE_BELOW:
		return State.SMOKING
	return State.OK


## Direct damage that is not a crash, e.g. bullets.
func hit(amount: float) -> void:
	health = maxf(health - amount, 0.0)


func wreck() -> void:
	health = 0.0


func repair() -> void:
	health = 100.0
