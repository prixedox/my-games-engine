class_name NightLights
extends RefCounted
## Materials that glow after dark (lamp heads, lit windows, car lamps). DayCycle
## scales their emission with the night factor; builders register them.

static var _entries: Array[Dictionary] = []
static var _night := 0.0


## Registers `mat` to glow at `energy` at full night. Registering twice is harmless.
static func register(mat: StandardMaterial3D, energy: float) -> void:
	for e in _entries:
		if e.mat == mat:
			return
	mat.emission_enabled = true
	mat.emission_energy_multiplier = 0.0
	# Kept with the material, so a saved copy (GroundCache) registers again when loaded.
	mat.set_meta(&"night_energy", energy)
	_entries.append({mat = mat, energy = energy})


## The energy `mat` was registered to glow at, or -1 when it is not registered.
static func energy_of(mat: StandardMaterial3D) -> float:
	for e in _entries:
		if e.mat == mat:
			return e.energy
	return -1.0


static func apply(night: float) -> void:
	_night = night
	for e in _entries:
		e.mat.emission_energy_multiplier = e.energy * night


static func clear() -> void:
	_entries.clear()
	_night = 0.0


## The night factor last applied: 0 in daylight, 1 at full night.
static func level() -> float:
	return _night


static func count() -> int:
	return _entries.size()


## True when every registered light glows at `fraction` of its full energy or more.
static func all_at_least(fraction: float) -> bool:
	return _entries.all(func(e: Dictionary) -> bool: return e.mat.emission_energy_multiplier >= e.energy * fraction - 0.0001)
