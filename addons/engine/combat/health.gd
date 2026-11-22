class_name Health
extends RefCounted
## Health and armour. Armour soaks ARMOUR_SHARE of each hit while it lasts.

const ARMOUR_SHARE := 0.6
const MAX_ARMOUR := 100.0

var max_hp: float
var hp: float
var armour := 0.0


func _init(maximum := 100.0) -> void:
	max_hp = maximum
	hp = maximum


## Applies a hit and returns the health actually lost.
func damage(amount: float) -> float:
	var soaked := minf(amount * ARMOUR_SHARE, armour)
	armour -= soaked
	var lost := minf(amount - soaked, hp)
	hp -= lost
	return lost


func heal(amount: float) -> void:
	hp = minf(hp + amount, max_hp)


func add_armour(amount: float) -> void:
	armour = minf(armour + amount, MAX_ARMOUR)


func is_dead() -> bool:
	return hp <= 0.0


func reset() -> void:
	hp = max_hp
	armour = 0.0
