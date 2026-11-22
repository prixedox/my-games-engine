extends GutTest


## A small hand-built graph: 0 - 1 - 2 - 3 (dead end at 3), with 1 also linked to 4.
func _graph() -> WalkGraph:
	var g := WalkGraph.new()
	g.points = PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(20, 0), Vector2(30, 0), Vector2(10, 10)])
	g.neighbours = [PackedInt32Array([1]), PackedInt32Array([0, 2, 4]), PackedInt32Array([1, 3]), PackedInt32Array([2]), PackedInt32Array([1])]
	return g


func test_arrive_avoids_backtrack() -> void:
	for seed in 20:
		var b := PedBrain.new(_graph(), 0, seed)
		assert_eq(b.target, 1)
		b.arrive()
		assert_ne(b.target, 0, "seed %d does not walk straight back" % seed)
		assert_true(b.target in [2, 4])


func test_dead_end_turns_back() -> void:
	var b := PedBrain.new(_graph(), 2, 0)
	b.target = 3
	b.previous = 2
	b.arrive()
	assert_eq(b.target, 2)


func test_blocked_three_seconds_turns_back() -> void:
	var b := PedBrain.new(_graph(), 0, 0)
	b.arrive()
	var was := b.target
	b.blocked(2.9)
	assert_eq(b.target, was)
	b.blocked(0.2)
	assert_eq(b.target, 1, "turned back to where it came from")
	assert_eq(b.previous, was)


func test_clear_resets_blocked_time() -> void:
	var b := PedBrain.new(_graph(), 0, 0)
	b.blocked(2.9)
	b.clear()
	b.blocked(2.9)
	assert_eq(b.target, 1)


func test_flee_picks_farthest() -> void:
	# Between node 1 and the next node; the threat stands at node 3's end.
	var b := PedBrain.new(_graph(), 0, 0)
	b.arrive()
	b.flee_from(Vector2(30, 0))
	assert_true(b.is_fleeing())
	assert_eq(b.target, 0, "runs to the neighbour of node 1 farthest from the threat")


func test_fleeing_arrive_keeps_running_away() -> void:
	var b := PedBrain.new(_graph(), 2, 0)
	b.target = 1
	b.previous = 2
	b.flee_from(Vector2(30, 0))
	b.arrive()
	assert_eq(b.target, 0)


func test_flee_expires() -> void:
	var b := PedBrain.new(_graph(), 0, 0)
	b.flee_from(Vector2(30, 0))
	b.tick(PedBrain.FLEE_TIME + 0.1)
	assert_eq(b.fleeing_s, 0.0)
	assert_false(b.is_fleeing())


func test_some_arrivals_stop_to_stand_about_for_a_while() -> void:
	var b := PedBrain.new(_graph(), 0, 5)
	var stops := 0
	for i in 200:
		b.loiter_s = 0.0
		b.arrive()
		if b.is_loitering():
			stops += 1
			assert_between(b.loiter_s, PedBrain.LOITER_MIN_S, PedBrain.LOITER_MAX_S)
	assert_between(stops, 10, 60, "a minority of stops, not none and not most")
	b.tick(PedBrain.LOITER_MAX_S)
	assert_false(b.is_loitering(), "everyone walks on eventually")


func test_a_threat_ends_loitering() -> void:
	var b := PedBrain.new(_graph(), 0, 5)
	b.loiter_s = 10.0
	b.flee_from(Vector2(0, 0))
	assert_false(b.is_loitering())
