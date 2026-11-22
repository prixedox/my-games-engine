extends GutTest


func test_starts_clear_and_dry() -> void:
	var w := Weather.new(7)
	assert_eq(w.overcast, 0.0)
	assert_eq(w.rain, 0.0)


func test_every_kind_turns_up_over_a_long_run() -> void:
	var w := Weather.new(7)
	var seen := {}
	for minute in 60 * 24 * 20:
		w.tick(1.0)
		seen[w.kind] = true
	assert_eq(seen.size(), Weather.Kind.size(), "twenty days hold clear, cloudy and rainy spells")


func test_changes_blend_and_rain_needs_clouds() -> void:
	var w := Weather.new(3)
	var last := w.overcast
	for minute in 60 * 24 * 10:
		w.tick(1.0)
		assert_lte(absf(w.overcast - last), 1.0 / Weather.BLEND_MINUTES + 0.0001, "no sudden jump in the sky")
		assert_lte(w.rain, w.overcast, "rain from a clear sky")
		last = w.overcast
