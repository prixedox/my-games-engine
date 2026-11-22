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
