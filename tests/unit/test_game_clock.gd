extends GutTest


func test_starts_at_four_pm() -> void:
	assert_eq(GameClock.new().hhmm(), "16:00")


func test_one_second_is_one_minute() -> void:
	var c := GameClock.new()
	c.tick(90.0)
	assert_eq(c.hhmm(), "17:30")


func test_wraps_at_midnight() -> void:
	var c := GameClock.new(23 * 60 + 59)
	c.tick(2.0)
	assert_eq(c.hhmm(), "00:01")
	assert_almost_eq(c.minutes, 1.0, 0.001)


func test_night_factor_bands() -> void:
	assert_eq(GameClock.new(12 * 60).night_factor(), 0.0)
	assert_eq(GameClock.new(22 * 60).night_factor(), 1.0)
	assert_eq(GameClock.new(3 * 60).night_factor(), 1.0)
	assert_almost_eq(GameClock.new(20 * 60).night_factor(), 0.5, 0.001)
	assert_almost_eq(GameClock.new(6 * 60).night_factor(), 0.5, 0.001)


func test_sun_elevation_keypoints() -> void:
	assert_almost_eq(GameClock.new(0).sun_elevation_deg(), -10.0, 0.001)
	assert_almost_eq(GameClock.new(6 * 60).sun_elevation_deg(), 0.0, 0.001)
	assert_almost_eq(GameClock.new(13 * 60).sun_elevation_deg(), 55.0, 0.001)
	assert_almost_eq(GameClock.new(20 * 60).sun_elevation_deg(), 0.0, 0.001)


func test_dusk_peaks_with_the_sun_low_and_vanishes_by_day_and_night() -> void:
	var at := func(hours: float) -> float: return GameClock.new(hours * 60.0).dusk_factor()
	assert_eq(at.call(12.0), 0.0, "noon")
	assert_eq(at.call(23.0), 0.0, "deep night")
	assert_gt(at.call(19.75), 0.8, "sunset glows")
	assert_gt(at.call(6.25), 0.5, "sunrise glows")
	assert_between(at.call(18.0), 0.0, at.call(19.75), "the glow builds as the sun sinks")
