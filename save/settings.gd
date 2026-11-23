class_name Settings
extends RefCounted
## Player preferences, kept in a ConfigFile apart from the save game.

const MIN_SENSITIVITY := 0.2
const MAX_SENSITIVITY := 3.0

## How much the renderer does; GraphicsQuality says what each level turns on.
enum Quality { LOW, MEDIUM, HIGH }

var mouse_sensitivity := 1.0:
	set(v):
		mouse_sensitivity = clampf(v, MIN_SENSITIVITY, MAX_SENSITIVITY)
## Master volume, 0 (silent) to 1 (full).
var master_volume := 0.8:
	set(v):
		master_volume = clampf(v, 0.0, 1.0)
## Music volume, 0 (silent) to 1 (full), on top of the master volume.
var music_volume := 0.7:
	set(v):
		music_volume = clampf(v, 0.0, 1.0)
## Whether the game fills the screen instead of a window.
var fullscreen := false
var quality := Quality.HIGH:
	set(v):
		quality = clampi(v, Quality.LOW, Quality.HIGH) as Quality
## What the last `load` could not use, one line per value: file, key, what was there and what was kept.
var problems: Array[String] = []


## Reads `path`. A missing or unreadable file returns its error and keeps every default; a value of the
## wrong type keeps its default and is listed in `problems` (and warned about), the rest still load.
func load(path: String) -> Error:
	problems.clear()
	var cfg := ConfigFile.new()
	var err := cfg.load(path)
	if err != OK:
		return err
	mouse_sensitivity = _number(cfg, path, "controls", "mouse_sensitivity", mouse_sensitivity)
	master_volume = _number(cfg, path, "audio", "master_volume", master_volume)
	music_volume = _number(cfg, path, "audio", "music_volume", music_volume)
	fullscreen = _flag(cfg, path, "display", "fullscreen", fullscreen)
	quality = int(_number(cfg, path, "display", "quality", quality)) as Quality
	return OK


func save(path: String) -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value("controls", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("display", "fullscreen", fullscreen)
	cfg.set_value("display", "quality", quality)
	return cfg.save(path)


func _number(cfg: ConfigFile, path: String, section: String, key: String, kept: float) -> float:
	var v: Variant = cfg.get_value(section, key, kept)
	if v is float or v is int:
		return v
	_problem(path, section, key, v, "a number", kept)
	return kept


func _flag(cfg: ConfigFile, path: String, section: String, key: String, kept: bool) -> bool:
	var v: Variant = cfg.get_value(section, key, kept)
	if v is bool:
		return v
	_problem(path, section, key, v, "true or false", kept)
	return kept


func _problem(path: String, section: String, key: String, found: Variant, wanted: String, kept: Variant) -> void:
	var line := "%s: [%s] %s = %s is not %s; kept %s" % [path, section, key, var_to_str(found), wanted, kept]
	problems.append(line)
	push_warning("Settings: " + line)
