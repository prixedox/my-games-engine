class_name SoundBank
extends RefCounted
## Makes each sound (and each variant of it) once and keeps the stream for every player.

## Sounds heard over and over get a few takes, so steps and birds do not repeat exactly.
const VARIANTS := {&"step_asphalt": 4, &"step_pavement": 4, &"step_grass": 4, &"bird": 3, &"dog": 2}
const SEED := 1991

static var _streams: Dictionary = {}
## Kept apart from _streams so warm_music can run on its own worker beside warm.
static var _music: Dictionary = {}


## Builds every sound now, so nothing is synthesised mid-game. Safe on a worker thread
## as long as nothing else asks for a stream until it is done.
static func warm() -> void:
	for name in SoundGen.NAMES:
		for v in variants(name):
			stream(name, v)


static func variants(name: StringName) -> int:
	return VARIANTS.get(name, 1)


static func stream(name: StringName, variant := 0) -> AudioStreamWAV:
	var key := "%s:%d" % [name, variant]
	if not _streams.has(key):
		_streams[key] = Synth.to_stream(SoundGen.make(name, SEED + variant), name in SoundGen.LOOPS)
	return _streams[key]


## Builds every music cue now; safe on a worker thread beside warm.
static func warm_music() -> void:
	for name in MusicGen.NAMES:
		music(name)


static func music(name: StringName) -> AudioStreamWAV:
	if not _music.has(name):
		_music[name] = Synth.to_stream(MusicGen.make(name), true)
	return _music[name]
