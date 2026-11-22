class_name PedBrain
extends RefCounted
## Where a pedestrian walks next on the WalkGraph. The pedestrian is always on the
## edge from `previous` (the last node reached) to `target`.

const TURN_BACK_AFTER := 3.0
const FLEE_TIME := 8.0
## Now and then someone stops at a waypoint to stand about, so the estate is not a
## treadmill of walkers and the idle habits (smoking, watch, arms crossed) get seen.
const LOITER_CHANCE := 0.15
const LOITER_MIN_S := 4.0
const LOITER_MAX_S := 14.0

var graph: WalkGraph
var target: int
var previous: int
var fleeing_s := 0.0
var loiter_s := 0.0

var _rng := RandomNumberGenerator.new()
var _blocked_s := 0.0
var _threat := Vector2.ZERO


func _init(walk_graph: WalkGraph, start: int, seed: int) -> void:
	graph = walk_graph
	_rng.seed = seed
	previous = start
	target = start
	arrive()


func is_fleeing() -> bool:
	return fleeing_s > 0.0


func is_loitering() -> bool:
	return loiter_s > 0.0 and not is_fleeing()


## Called when the pedestrian reaches `target`: choose the next edge.
func arrive() -> void:
	var at := target
	var options := Array(graph.neighbours[at])
	if is_fleeing():
		target = _farthest_from_threat(options)
	else:
		var forward := options.filter(func(n: int) -> bool: return n != previous)
		if forward.is_empty():
			target = previous
		else:
			target = forward[_rng.randi() % forward.size()]
		if _rng.randf() < LOITER_CHANCE:
			loiter_s = _rng.randf_range(LOITER_MIN_S, LOITER_MAX_S)
	previous = at
	_blocked_s = 0.0


func blocked(dt: float) -> void:
	_blocked_s += dt
	if _blocked_s >= TURN_BACK_AFTER:
		var t := target
		target = previous
		previous = t
		_blocked_s = 0.0


func clear() -> void:
	_blocked_s = 0.0


func flee_from(threat: Vector2) -> void:
	_threat = threat
	fleeing_s = FLEE_TIME
	loiter_s = 0.0
	var options := Array(graph.neighbours[previous])
	target = _farthest_from_threat(options)


func tick(dt: float) -> void:
	fleeing_s = maxf(fleeing_s - dt, 0.0)
	loiter_s = maxf(loiter_s - dt, 0.0)


func _farthest_from_threat(options: Array) -> int:
	var best: int = options[0]
	for n: int in options:
		if graph.points[n].distance_to(_threat) > graph.points[best].distance_to(_threat):
			best = n
	return best
