extends GutTest

const DT := 1.0 / 60.0

var w: Wanted


func before_each() -> void:
	w = Wanted.new()


func _elapse(seconds: float, seen: bool) -> void:
	for i in roundi(seconds / DT):
		w.tick(DT, seen)


func test_crime_raises_to_its_level() -> void:
	w.report(Wanted.Crime.GUNFIRE)
	assert_eq(w.stars, 1)
	w.report(Wanted.Crime.MURDER)
	assert_eq(w.stars, 2)


func test_lower_crime_never_lowers() -> void:
	w.report(Wanted.Crime.MURDER)
	w.report(Wanted.Crime.ASSAULT)
	assert_eq(w.stars, 2)


func test_capped_at_two() -> void:
	for i in 5:
		w.report(Wanted.Crime.ASSAULT_OFFICER)
	assert_eq(w.stars, Wanted.MAX_STARS)


func test_unseen_thirty_seconds_drops_one_star() -> void:
	w.report(Wanted.Crime.MURDER)
	_elapse(Wanted.DECAY_S - 0.5, false)
	assert_eq(w.stars, 2)
	_elapse(1.0, false)
	assert_eq(w.stars, 1)
	_elapse(Wanted.DECAY_S, false)
	assert_eq(w.stars, 0)


func test_seen_resets_timer() -> void:
	w.report(Wanted.Crime.GUNFIRE)
	_elapse(20.0, false)
	_elapse(DT, true)
	_elapse(20.0, false)
	assert_eq(w.stars, 1, "the sighting restarted the 30 s")


func test_new_crime_resets_timer() -> void:
	w.report(Wanted.Crime.GUNFIRE)
	_elapse(25.0, false)
	w.report(Wanted.Crime.GUNFIRE)
	_elapse(25.0, false)
	assert_eq(w.stars, 1)


func test_clear() -> void:
	w.report(Wanted.Crime.MURDER)
	w.clear()
	assert_eq(w.stars, 0)


func test_changed_signal() -> void:
	watch_signals(w)
	w.report(Wanted.Crime.GUNFIRE)
	assert_signal_emitted_with_parameters(w, "changed", [1])
	w.report(Wanted.Crime.ASSAULT)
	assert_signal_emit_count(w, "changed", 1, "no change, no signal")


func test_no_decay_while_police_are_still_on_their_way() -> void:
	w.report(Wanted.Crime.GUNFIRE)
	for i in roundi((Wanted.DECAY_S + 10.0) / DT):
		w.tick(DT, false, false)
	assert_eq(w.stars, 1, "nobody is searching yet, so nobody has been lost")
