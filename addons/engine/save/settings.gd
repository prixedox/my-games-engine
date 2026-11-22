class_name Settings
extends RefCounted
## Player preferences, kept in a ConfigFile apart from the save game.

const MIN_SENSITIVITY := 0.2
const MAX_SENSITIVITY := 3.0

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


func load(path: String) -> Error:
	var cfg := ConfigFile.new()
	var err := cfg.load(path)
	if err != OK:
		return err
	mouse_sensitivity = float(cfg.get_value("controls", "mouse_sensitivity", 1.0))
	master_volume = float(cfg.get_value("audio", "master_volume", 0.8))
	music_volume = float(cfg.get_value("audio", "music_volume", 0.7))
	fullscreen = bool(cfg.get_value("display", "fullscreen", false))
	return OK


func save(path: String) -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value("controls", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("display", "fullscreen", fullscreen)
	return cfg.save(path)
