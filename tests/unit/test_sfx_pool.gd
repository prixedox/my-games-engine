extends GutTest

var _sfx: Sfx
var _camera: Camera3D


func before_each() -> void:
	_camera = Camera3D.new()
	add_child_autofree(_camera)
	_camera.make_current()
	_sfx = Sfx.new()
	add_child_autofree(_sfx)
	_sfx.setup(func(_pos: Vector3) -> StringName: return &"grass")


func test_pool_never_grows_past_its_voices() -> void:
	var sounds := [&"shot_pistol", &"shot_vosa", &"crash_heavy", &"door_close", &"hit_bat", &"step_asphalt"]
	for i in Sfx.VOICES * 3:
		_sfx.play(sounds[i % sounds.size()], Vector3(0, 0, -5))
	assert_eq(_sfx.voice_count(), Sfx.VOICES)
	assert_eq(_sfx.get_children().filter(func(n: Node) -> bool: return n is AudioStreamPlayer3D).size(), Sfx.VOICES, "no players made on demand")
	assert_lte(_sfx.busy(), Sfx.VOICES)


func test_full_pool_cuts_the_oldest_short() -> void:
	var sounds := [&"shot_pistol", &"shot_vosa", &"shot_shotgun", &"door_open", &"door_close", &"step_asphalt"]
	var first: AudioStreamPlayer3D
	for i in Sfx.VOICES:
		var v := _sfx.play(sounds[i % sounds.size()], Vector3.ZERO)
		if i == 0:
			first = v
	await wait_physics_frames(1)
	assert_eq(_sfx.busy(), Sfx.VOICES, "every voice busy")
	var stolen := _sfx.play(&"hit_punch", Vector3.ZERO)
	assert_same(stolen, first, "the longest-playing voice is reused")


func test_same_sound_is_capped() -> void:
	var limit: int = Sfx.PROFILES[&"impact_dust"].limit
	for i in limit:
		assert_not_null(_sfx.play(&"impact_dust", Vector3.ZERO))
	assert_null(_sfx.play(&"impact_dust", Vector3.ZERO), "a shotgun's pellets do not make eight ticks")


func test_out_of_earshot_is_not_played() -> void:
	assert_null(_sfx.play(&"door_close", Vector3(0, 0, 200)))
	assert_not_null(_sfx.play(&"shot_shotgun", Vector3(0, 0, 150)), "a gunshot carries")
	assert_eq(_sfx.busy(), 1)


func test_footstep_uses_the_ground() -> void:
	var v := _sfx.step(Vector3(0, 0, -2), 0.0)
	assert_not_null(v)
	var grass := range(SoundBank.variants(&"step_grass")).map(func(k: int) -> AudioStreamWAV: return SoundBank.stream(&"step_grass", k))
	assert_has(grass, v.stream, "a step on grass sounds like grass")
	assert_null(_sfx.step(Vector3(0, 0, -40), 0.0), "nobody hears a step 40 m away")


func test_static_helpers_are_silent_without_a_pool() -> void:
	remove_child(_sfx)
	Sfx.at(&"shot_pistol", Vector3.ZERO)
	Sfx.ui(&"click")
	assert_eq(_sfx.busy(), 0)
	add_child(_sfx)


func test_a_game_registers_its_own_sound_and_footing() -> void:
	SoundBank.register(&"test_hiss", func(_seed: int) -> PackedFloat32Array: return Synth.noise(0.1, RandomNumberGenerator.new()), 2)
	Sfx.register(&"test_hiss", {range = 20.0, unit = 2.0, db = -3.0, limit = 2})
	Sfx.register_footing(&"test_regolith", &"step_dirt")
	var v := _sfx.play(&"test_hiss", Vector3.ZERO)
	assert_not_null(v)
	assert_eq(v.max_distance, 20.0)
	assert_eq(SoundBank.variants(&"test_hiss"), 2)
	_sfx.setup(func(_pos: Vector3) -> StringName: return &"test_regolith")
	assert_not_null(_sfx.step(Vector3.ZERO, 0.0), "the game's surface steps on dirt")
	assert_eq(_sfx.sounding().count(&"step_dirt"), 1)


func test_every_footing_has_a_sound() -> void:
	for surface: StringName in Sfx.STEPS:
		assert_true(Sfx.STEPS[surface] in SoundGen.NAMES, "%s steps on a sound SoundGen makes" % surface)
		assert_true(Sfx.PROFILES.has(Sfx.STEPS[surface]), "%s step has a profile" % surface)
