class_name AudioBuses
extends RefCounted
## The mixer, set up in code: SFX, Ambience, UI and Music feed Master, and a limiter on Master
## keeps a firefight beside a siren from clipping. World sounds (SFX and Ambience) carry
## a lowpass and a pitch shift that follow Engine.time_scale for the slow-motion death.

const SFX := &"SFX"
const AMBIENCE := &"Ambience"
const UI := &"UI"
const MUSIC := &"Music"
const WORLD: Array[StringName] = [SFX, AMBIENCE]
## Effect slots on each world bus.
const LOWPASS := 0
const PITCH := 1
## Cutoff at normal speed (wide open) and at a standstill; slow motion sits in between.
const OPEN_HZ := 20000.0
const SLOW_HZ := 500.0


## Adds the buses and effects once; later calls find them in place.
static func ensure() -> void:
	if AudioServer.get_bus_index(SFX) != -1:
		return
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -0.5
	AudioServer.add_bus_effect(0, limiter)
	for bus: StringName in [SFX, AMBIENCE, UI, MUSIC]:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus)
		AudioServer.set_bus_send(i, &"Master")
	for bus in WORLD:
		var i := AudioServer.get_bus_index(bus)
		AudioServer.add_bus_effect(i, AudioEffectLowPassFilter.new(), LOWPASS)
		AudioServer.add_bus_effect(i, AudioEffectPitchShift.new(), PITCH)
		AudioServer.set_bus_effect_enabled(i, LOWPASS, false)
		AudioServer.set_bus_effect_enabled(i, PITCH, false)
	# Ambience sits under the action; the UI cuts through it.
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(AMBIENCE), -6.0)


## Master volume, 0 (silent) to 1 (full).
static func set_master_volume(linear: float) -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(linear))
	AudioServer.set_bus_mute(0, linear <= 0.0)


## Music volume, 0 (silent) to 1 (full), on top of the master volume.
static func set_music_volume(linear: float) -> void:
	var i := AudioServer.get_bus_index(MUSIC)
	AudioServer.set_bus_volume_db(i, linear_to_db(linear))
	AudioServer.set_bus_mute(i, linear <= 0.0)


## Pitch and lowpass cutoff the world buses use at `time_scale`; full speed is untouched.
static func slow_motion(time_scale: float) -> Dictionary:
	var t := clampf(time_scale, 0.0, 1.0)
	return {pitch = lerpf(0.5, 1.0, t), cutoff_hz = SLOW_HZ * pow(OPEN_HZ / SLOW_HZ, t)}


## Bends the world buses to follow `time_scale`; the effects are off at full speed,
## so they cost nothing in normal play.
static func follow_time_scale(time_scale: float) -> void:
	var slow := time_scale < 0.999
	var look := slow_motion(time_scale)
	for bus in WORLD:
		var i := AudioServer.get_bus_index(bus)
		AudioServer.set_bus_effect_enabled(i, LOWPASS, slow)
		AudioServer.set_bus_effect_enabled(i, PITCH, slow)
		(AudioServer.get_bus_effect(i, LOWPASS) as AudioEffectLowPassFilter).cutoff_hz = look.cutoff_hz
		(AudioServer.get_bus_effect(i, PITCH) as AudioEffectPitchShift).pitch_scale = look.pitch
