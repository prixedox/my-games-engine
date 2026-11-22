class_name Wanted
extends RefCounted
## How badly the police want the player: 0 to MAX_STARS. Crimes raise it; each
## DECAY_S out of police sight (and without new crimes) takes a star away.

signal changed(stars: int)

enum Crime { GUNFIRE, ASSAULT, CARJACK, MURDER, ASSAULT_OFFICER, POLICE_CAR, EVADING }

const STARS := {
	Crime.GUNFIRE: 1, Crime.ASSAULT: 1, Crime.CARJACK: 1, Crime.EVADING: 1,
	Crime.MURDER: 2, Crime.ASSAULT_OFFICER: 2, Crime.POLICE_CAR: 2,
}
const MAX_STARS := 2
const DECAY_S := 30.0

var stars := 0

var _unseen_s := 0.0


func report(crime: Crime) -> void:
	_unseen_s = 0.0
	_set_stars(maxi(stars, mini(STARS[crime], MAX_STARS)))


## `searching`: police are close enough to be hunting the player. Stars only fade
## while they search and fail to see; police still on their way lose nobody.
func tick(dt: float, seen: bool, searching := true) -> void:
	if stars == 0 or seen or not searching:
		_unseen_s = 0.0
		return
	_unseen_s += dt
	if _unseen_s >= DECAY_S:
		_unseen_s = 0.0
		_set_stars(stars - 1)


func clear() -> void:
	_unseen_s = 0.0
	_set_stars(0)


func _set_stars(value: int) -> void:
	if value != stars:
		stars = value
		changed.emit(stars)
