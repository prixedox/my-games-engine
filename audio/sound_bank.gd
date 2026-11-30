class_name SoundBank
extends RefCounted
## Makes each sound (and each variant of it) once and keeps the stream for every player.

## Sounds heard over and over get a few takes, so steps and birds do not repeat exactly.
const VARIANTS := {
	&"step_asphalt": 4, &"step_pavement": 4, &"step_grass": 4, &"step_dirt": 4, &"step_rock": 4,
	&"step_snow": 4, &"step_metal": 4, &"step_water": 4, &"bird": 3, &"dog": 2,
}
const SEED := 1991

static var _streams: Dictionary = {}
## Sounds a game adds beside SoundGen's: name -> {make: Callable(seed: int) -> PackedFloat32Array, variants, loop}.
static var _recipes: Dictionary = {}
## Kept apart from _streams so warm_music can run on its own worker beside warm.
static var _music: Dictionary = {}


## Builds every sound now, so nothing is synthesised mid-game. Safe on a worker thread
## as long as nothing else asks for a stream until it is done.
static func warm() -> void:
	for name in SoundGen.NAMES + _recipes.keys():
		for v in variants(name):
			stream(name, v)


## Adds a game's own sound: `make` renders it from a seed (each variant gets its own), `loop` for beds
## and engines. Register before `warm`; a name SoundGen already makes is replaced by the game's.
static func register(name: StringName, make: Callable, variant_count := 1, loop := false) -> void:
	if variant_count < 1:
		push_error("SoundBank.register: '%s' needs at least one variant, got %d" % [name, variant_count])
		return
	_recipes[name] = {make = make, variants = variant_count, loop = loop}
	_forget_recipes_at_exit()
	for key: String in _streams.keys():
		if key.begins_with("%s:" % name):
			_streams.erase(key)


static func variants(name: StringName) -> int:
	return _recipes[name].variants if _recipes.has(name) else VARIANTS.get(name, 1)


static func stream(name: StringName, variant := 0) -> AudioStreamWAV:
	var key := "%s:%d" % [name, variant]
	if not _streams.has(key):
		if _recipes.has(name):
			var recipe: Dictionary = _recipes[name]
			_streams[key] = Synth.to_stream(recipe.make.call(SEED + variant), recipe.loop)
		else:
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


## A game's recipe is often a lambda; one still held in a static var when Godot frees scripts at exit
## corrupts the heap ("corrupted size vs. prev_size"), so let go of them when the tree shuts down.
static func _forget_recipes_at_exit() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree and not tree.root.tree_exiting.is_connected(_forget_recipes):
		tree.root.tree_exiting.connect(_forget_recipes)


static func _forget_recipes() -> void:
	_recipes.clear()
