class_name StoryDriver
extends Node
## Drives a mission's car along the lanes: to a destination, keeping a steady pace the
## player can follow, or away from a pursuer, rerouting to the far side of the map as
## they close in. Steers like TrafficDriver does, through Car.set_controls.

signal arrived

const LOOKAHEAD := 8.0
## Story places stand off the road (inside a gate, on a square) but never more than this far
## from a lane, so the car pulls up as near as the road allows.
const ARRIVE_RADIUS := 35.0
## A followed car keeps to the speed limit; a fleeing one floors it.
const ESCORT_CRUISE := 9.0
const FLEE_CRUISE := 15.0
const FLEE_JUNCTION := 7.0
## A fleeing driver picks a new way out this often, so a cut-off route gets abandoned.
const REROUTE_S := 3.0
const STUCK_S := 1.5
const BACK_UP_S := 1.0

var car: Car
var brain: TrafficBrain
var has_arrived := false

var _goal := Vector2.ZERO
var _pursuer: Node3D
var _quarry: Node3D
var _reroute_s := 0.0
var _stuck_s := 0.0
var _back_up_s := 0.0


## Puts a driver in `target`, heading for `goal` on the lane graph.
static func drive_to(target: Car, graph: LaneGraph, goal: Vector3) -> StoryDriver:
	var pos := Vector2(target.global_position.x, target.global_position.z)
	var d := _attach(target, graph, LaneRoute.best_start(graph, pos, Vector2(goal.x, goal.z)))
	d._goal = Vector2(goal.x, goal.z)
	d.brain.cruise = ESCORT_CRUISE
	d.brain.set_route(LaneRoute.find(graph, d.brain.lane, d._goal))
	return d


## Puts a driver in `target` who runs from `pursuer` and never arrives anywhere.
static func flee(target: Car, graph: LaneGraph, pursuer: Node3D) -> StoryDriver:
	var pos := Vector2(target.global_position.x, target.global_position.z)
	var d := _attach(target, graph, graph.nearest_lane(pos))
	d._pursuer = pursuer
	d.brain.cruise = FLEE_CRUISE
	d.brain.junction_speed = FLEE_JUNCTION
	return d


## Puts a driver in `target` who chases `quarry` (a car) along the lanes and never arrives.
static func chase(target: Car, graph: LaneGraph, quarry: Node3D) -> StoryDriver:
	var pos := Vector2(target.global_position.x, target.global_position.z)
	var d := _attach(target, graph, graph.nearest_lane(pos))
	d._quarry = quarry
	d.brain.cruise = FLEE_CRUISE
	d.brain.junction_speed = FLEE_JUNCTION
	return d


static func _attach(target: Car, graph: LaneGraph, lane: int) -> StoryDriver:
	var d := StoryDriver.new()
	d.name = "StoryDriver"
	d.car = target
	d.brain = TrafficBrain.new(graph, lane, target.get_instance_id())
	target.occupied = true
	target.add_child(d)
	return d


func _physics_process(delta: float) -> void:
	if car.is_wrecked():
		car.set_controls(0, 0, 0, true)
		set_physics_process(false)
		return
	var pos := Vector2(car.global_position.x, car.global_position.z)
	if _pursuer:
		_flee_route(pos, delta)
	elif _quarry:
		_chase_route(delta)
	elif not has_arrived and pos.distance_to(_goal) <= ARRIVE_RADIUS:
		has_arrived = true
		arrived.emit()
	if has_arrived:
		car.set_controls(0, 1, 0, car.forward_speed() < 0.5)
		return
	var aim := brain.steer_point(pos, LOOKAHEAD)
	var want := brain.target_speed(pos)
	_unstick(delta, want)
	if _back_up_s > 0.0:
		car.set_controls(0.0, 0.8, 0.0, false)
		return
	_steer_at(aim, want)


## Heads for whichever lane end lies furthest from the pursuer, chosen afresh now and then.
func _flee_route(pos: Vector2, delta: float) -> void:
	_reroute_s -= delta
	if _reroute_s > 0.0:
		return
	_reroute_s = REROUTE_S
	var from := Vector2(_pursuer.global_position.x, _pursuer.global_position.z)
	var best := pos
	for lane: Dictionary in brain.graph.lanes:
		var end: Vector2 = lane.points[lane.points.size() - 1]
		# Far from the pursuer, and not back past them.
		if end.distance_to(from) > best.distance_to(from) and (end - pos).dot(pos - from) > 0.0:
			best = end
	brain.set_route(LaneRoute.find(brain.graph, brain.lane, best))


## Heads for where the quarry is now, rerouted now and then as it runs.
func _chase_route(delta: float) -> void:
	_reroute_s -= delta
	if _reroute_s > 0.0 or not is_instance_valid(_quarry):
		return
	_reroute_s = REROUTE_S
	brain.set_route(LaneRoute.find(brain.graph, brain.lane, Vector2(_quarry.global_position.x, _quarry.global_position.z)))


func _unstick(delta: float, want: float) -> void:
	_back_up_s = maxf(_back_up_s - delta, 0.0)
	var trying := want > 2.0 and absf(car.forward_speed()) < 1.0 and _back_up_s == 0.0
	_stuck_s = _stuck_s + delta if trying else 0.0
	if _stuck_s >= STUCK_S:
		_stuck_s = 0.0
		_back_up_s = BACK_UP_S


func _steer_at(aim: Vector2, want: float) -> void:
	var pedals := car.pedals_for(want)
	car.set_controls(pedals.x, pedals.y, car.steer_to(aim), false)
