class_name Wetness
extends RefCounted
## Paving that darkens and turns glossy in the rain. GroundBuilder registers its surface
## materials; DayCycle applies how wet the weather has made them.

## Fully wet paving: this rough (a glossy film) and its colour darkened by this share.
const WET_ROUGHNESS := 0.4
const WET_DARKEN := 0.35

static var _entries: Array[Dictionary] = []
static var _wet := 0.0


## Registers `mat`, remembering its dry look. Registering twice is harmless.
static func register(mat: StandardMaterial3D) -> void:
	for e in _entries:
		if e.mat == mat:
			return
	# Kept with the material, so a saved copy (GroundCache) registers again when loaded.
	mat.set_meta(&"wetness", true)
	_entries.append({mat = mat, roughness = mat.roughness, color = mat.albedo_color})
	_wet_look(_entries[-1], _wet)


## `wet` is 0 for dry ground and 1 for soaked.
static func apply(wet: float) -> void:
	_wet = wet
	for e in _entries:
		_wet_look(e, wet)


static func clear() -> void:
	_entries.clear()
	_wet = 0.0


static func level() -> float:
	return _wet


static func _wet_look(e: Dictionary, wet: float) -> void:
	e.mat.roughness = lerpf(e.roughness, WET_ROUGHNESS, wet)
	e.mat.albedo_color = e.color.darkened(WET_DARKEN * wet)
