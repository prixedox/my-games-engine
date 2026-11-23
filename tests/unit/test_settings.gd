extends GutTest

const PATH := "user://test_settings_unit.cfg"


func after_each() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func test_defaults() -> void:
	assert_eq(Settings.new().mouse_sensitivity, 1.0)


func test_clamped() -> void:
	var s := Settings.new()
	s.mouse_sensitivity = 50.0
	assert_eq(s.mouse_sensitivity, Settings.MAX_SENSITIVITY)
	s.mouse_sensitivity = 0.0
	assert_eq(s.mouse_sensitivity, Settings.MIN_SENSITIVITY)


func test_round_trip() -> void:
	var s := Settings.new()
	s.mouse_sensitivity = 1.7
	assert_eq(s.save(PATH), OK)
	var t := Settings.new()
	assert_eq(t.load(PATH), OK)
	assert_almost_eq(t.mouse_sensitivity, 1.7, 0.0001)


func test_missing_file_keeps_defaults() -> void:
	var s := Settings.new()
	assert_eq(s.load("user://does_not_exist.cfg"), ERR_FILE_NOT_FOUND)
	assert_eq(s.mouse_sensitivity, 1.0)


func test_volume_defaults_clamps_and_round_trips() -> void:
	var s := Settings.new()
	assert_eq(s.master_volume, 0.8)
	s.master_volume = 3.0
	assert_eq(s.master_volume, 1.0)
	s.master_volume = -1.0
	assert_eq(s.master_volume, 0.0)
	s.master_volume = 0.35
	assert_eq(s.save(PATH), OK)
	var t := Settings.new()
	assert_eq(t.load(PATH), OK)
	assert_almost_eq(t.master_volume, 0.35, 0.0001)
	var cfg := ConfigFile.new()
	assert_eq(cfg.load(PATH), OK)
	assert_true(cfg.has_section_key("audio", "master_volume"), "kept in settings.cfg under [audio]")


func test_music_volume_defaults_clamps_and_round_trips() -> void:
	var s := Settings.new()
	assert_eq(s.music_volume, 0.7)
	s.music_volume = 2.0
	assert_eq(s.music_volume, 1.0)
	s.music_volume = 0.4
	assert_eq(s.save(PATH), OK)
	var t := Settings.new()
	assert_eq(t.load(PATH), OK)
	assert_almost_eq(t.music_volume, 0.4, 0.0001)
	var cfg := ConfigFile.new()
	assert_eq(cfg.load(PATH), OK)
	assert_true(cfg.has_section_key("audio", "music_volume"), "kept in settings.cfg under [audio]")


func test_fullscreen_defaults_off_and_round_trips() -> void:
	var s := Settings.new()
	assert_false(s.fullscreen)
	s.fullscreen = true
	assert_eq(s.save(PATH), OK)
	var t := Settings.new()
	assert_eq(t.load(PATH), OK)
	assert_true(t.fullscreen)


func test_quality_defaults_high_clamps_and_round_trips() -> void:
	var s := Settings.new()
	assert_eq(s.quality, Settings.Quality.HIGH)
	s.quality = 9 as Settings.Quality
	assert_eq(s.quality, Settings.Quality.HIGH)
	s.quality = Settings.Quality.LOW
	assert_eq(s.save(PATH), OK)
	var t := Settings.new()
	assert_eq(t.load(PATH), OK)
	assert_eq(t.quality, Settings.Quality.LOW)


func test_a_bad_value_is_named_and_the_rest_still_load() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("controls", "mouse_sensitivity", "fast")
	cfg.set_value("audio", "master_volume", 0.3)
	assert_eq(cfg.save(PATH), OK)
	var s := Settings.new()
	assert_eq(s.load(PATH), OK)
	assert_eq(s.mouse_sensitivity, 1.0, "kept")
	assert_almost_eq(s.master_volume, 0.3, 0.0001, "the good value still loads")
	assert_eq(s.problems.size(), 1)
	assert_string_contains(s.problems[0], "mouse_sensitivity")
	assert_string_contains(s.problems[0], PATH)


func test_every_quality_level_says_what_it_turns_on() -> void:
	for q: int in Settings.Quality.values():
		var l := GraphicsQuality.level(q as Settings.Quality)
		for key: String in ["render_scale", "shadow_m", "soft_shadows", "ssao", "ssil", "glow", "volumetric_fog"]:
			assert_true(l.has(key), "level %d has %s" % [q, key])


func test_low_quality_drops_shadows_and_scales_down() -> void:
	var viewport := SubViewport.new()
	add_child_autofree(viewport)
	var env := Environment.new()
	var sun := DirectionalLight3D.new()
	autofree(sun)
	GraphicsQuality.apply(Settings.Quality.LOW, viewport, env, sun)
	assert_almost_eq(viewport.scaling_3d_scale, 0.7, 0.0001)
	assert_false(sun.shadow_enabled)
	assert_false(env.ssao_enabled)
	GraphicsQuality.apply(Settings.Quality.HIGH, viewport, env, sun)
	assert_true(sun.shadow_enabled)
	assert_eq(sun.directional_shadow_max_distance, 140.0)
	assert_true(env.ssil_enabled)
