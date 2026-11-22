extends GutTest

var _clock: GameClock
var _weather: Weather
var _layers: SkyLayers


func before_each() -> void:
	_clock = GameClock.new(12 * 60)
	var sun := DirectionalLight3D.new()
	add_child_autofree(sun)
	_layers = SkyLayers.new()
	add_child_autofree(_layers)
	_weather = Weather.new()
	_layers.setup(_clock, sun, _weather)


func test_has_clouds_and_stars() -> void:
	assert_not_null(_layers.get_node_or_null("Clouds"))
	assert_not_null(_layers.get_node_or_null("Stars"))


func test_clouds_white_by_day_dark_at_night_glowing_at_dusk() -> void:
	var noon: Dictionary = _layers.cloud_colours()
	_clock.minutes = 0.0
	var night: Dictionary = _layers.cloud_colours()
	_clock.minutes = 19.75 * 60.0
	var dusk: Dictionary = _layers.cloud_colours()
	assert_gt(noon.lit.get_luminance(), 0.8)
	assert_lt(night.lit.get_luminance(), 0.25)
	assert_eq(noon.glow, 0.0)
	assert_gt(dusk.glow, 0.3, "sunset paints the clouds")


func test_overcast_closes_and_greys_the_sky() -> void:
	var fair: Dictionary = _layers.cloud_colours()
	_weather.overcast = 1.0
	var grey: Dictionary = _layers.cloud_colours()
	assert_lt(grey.coverage, fair.coverage, "more of the sky is cloud")
	assert_lt(grey.lit.get_luminance(), fair.lit.get_luminance())


func test_rain_falls_only_when_the_weather_rains() -> void:
	var rain := Rain.new()
	add_child_autofree(rain)
	rain.setup(_weather)
	assert_false(rain.emitting)
	_weather.overcast = 1.0
	_weather.rain = 0.6
	await wait_frames(2)
	assert_true(rain.emitting)
	assert_almost_eq(rain.amount_ratio, 0.6, 0.001)
