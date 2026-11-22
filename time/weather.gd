class_name Weather
extends RefCounted
## Clear, cloudy or rainy spells that last a few game hours and blend into each other.
## DayCycle and SkyLayers read `overcast` and `rain`; nothing here touches the scene.

enum Kind { CLEAR, CLOUDY, RAIN }

## [kind, chance]: mostly fair, as a game that is mostly played in sunshine should be.
const CHANCES := [[Kind.CLEAR, 0.55], [Kind.CLOUDY, 0.3], [Kind.RAIN, 0.15]]
const SPELL_MIN_MINUTES := 120.0
const SPELL_MAX_MINUTES := 360.0
## Game minutes for a full change, so clouds gather before the rain starts.
const BLEND_MINUTES := 30.0
const TARGETS := {
	Kind.CLEAR: [0.0, 0.0],
	Kind.CLOUDY: [0.75, 0.0],
	Kind.RAIN: [1.0, 1.0],
}

## 0 clear sky, 1 a full grey cover.
var overcast := 0.0
## 0 dry, 1 steady rain.
var rain := 0.0
var kind := Kind.CLEAR

var _rng := RandomNumberGenerator.new()
var _spell_left := 0.0


func _init(seed: int = 1991) -> void:
	_rng.seed = seed
	_spell_left = _rng.randf_range(SPELL_MIN_MINUTES, SPELL_MAX_MINUTES)


## Advances by `minutes` of game time.
func tick(minutes: float) -> void:
	_spell_left -= minutes
	if _spell_left <= 0.0:
		kind = _pick()
		_spell_left = _rng.randf_range(SPELL_MIN_MINUTES, SPELL_MAX_MINUTES)
	var target: Array = TARGETS[kind]
	var step := minutes / BLEND_MINUTES
	overcast = move_toward(overcast, target[0], step)
	# Rain only falls from a sky that has already clouded over.
	rain = minf(move_toward(rain, target[1], step), overcast)


func _pick() -> Kind:
	var roll := _rng.randf()
	for entry: Array in CHANCES:
		roll -= entry[1]
		if roll <= 0.0:
			return entry[0]
	return CHANCES[-1][0]
