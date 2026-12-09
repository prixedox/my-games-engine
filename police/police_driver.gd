class_name PoliceDriver
extends Node
## Drives a police car to the player: along a lane route from afar, straight at
## them up close. Stops short of a player on foot; rams a player in a car.

signal arrived_at_target

const CRUISE := 14.0
const JUNCTION := 5.0
const LOOKAHEAD := 8.0
const PURSUIT_RANGE := 60.0
const STOP_AT := 9.0
const ARRIVED_WITHIN := 10.0
## Stopped this long within GOOD_ENOUGH (a lamp post, a parked car in the way): the
## officers get out and run the rest.
const STALLED_S := 1.0
const GOOD_ENOUGH := 40.0
const REROUTE_S := 3.0
const VIEW_POINT_REACHED := 6.0
## Stuck (a car waiting at a junction, a lamp post), or shoving a car along (one that pulled
## over for the siren with no room to): back up, then swing through the other lane for a while.
const STUCK_AFTER := 1.5
const BACK_UP_S := 1.0
const SWING_S := 4.0
## Backed off this many times in a row without getting going (tangled with a car at a junction):
## within GIVE_UP_WITHIN of the player the officers get out and run.
const GIVE_UP_TRIES := 3
const GIVE_UP_WITHIN := 150.0
## Getting this far from where the backing off began counts as got going again (a burst of
## speed back and forth at the same junction does not).
const GOT_AWAY := 25.0
## A car in this box at the front bumper is being pushed, not followed: the police car backs off.
const BUMPER_BOX := Vector3(2.0, 1.0, 1.2)

var brain: TrafficBrain
var car: Car
var target: Player
## True once the car has stopped close to a player on foot.
var arrived := false

var _reroute_s := 0.0
var _probe := PhysicsShapeQueryParameters3D.new()
var _bumper := PhysicsShapeQueryParameters3D.new()
var _stalled_s := 0.0
var _stuck_s := 0.0
var _back_up_s := 0.0
var _swing_s := 0.0
var _last_steer := 0.0
## The lane point the player can be seen from, refreshed with each reroute; `_no_view` when none can.
var _seen_from := Vector2.INF
var _no_view := false
## With no view of the player, the lane point nearest them: as near as the car can get (a player in
## a park far from any road). Refreshed with each reroute.
var _road_end := Vector2.INF
var _tries := 0
var _tries_from := Vector2.INF


static func attach(police_car: Car, graph: LaneGraph, lane: int, player: Player) -> PoliceDriver:
	var d := PoliceDriver.new()
	d.name = "PoliceDriver"
	d.car = police_car
	d.target = player
	d.brain = TrafficBrain.new(graph, lane, police_car.get_instance_id())
	d.brain.cruise = CRUISE
	d.brain.junction_speed = JUNCTION
	var box := BoxShape3D.new()
	box.size = Vector3(2.4, 1.2, 8.0)
	d._probe.shape = box
	d._probe.collision_mask = Layers.VEHICLES
	d._probe.exclude = [police_car.get_rid()]
	var touch := BoxShape3D.new()
	touch.size = BUMPER_BOX
	d._bumper.shape = touch
	d._bumper.collision_mask = Layers.VEHICLES
	d._bumper.exclude = [police_car.get_rid()]
	police_car.occupied = true
	police_car.siren = true
	police_car.add_child(d)
	return d


## Give up the chase: lights off, back to wandering the lanes.
func leave() -> void:
	target = null
	arrived = false
	car.siren = false
	brain.cruise = TrafficBrain.CRUISE
	brain.junction_speed = TrafficBrain.JUNCTION
	brain.set_route(PackedInt32Array())


func _physics_process(delta: float) -> void:
	if car.is_wrecked():
		car.siren = false
		set_physics_process(false)
		return
	var pos := Vector2(car.global_position.x, car.global_position.z)
	var aim := brain.steer_point(pos, LOOKAHEAD)
	var want := brain.target_speed(pos)
	if target and is_instance_valid(target):
		var goal := Vector2(target.global_position.x, target.global_position.z)
		var dist := pos.distance_to(goal)
		var held_by_car := false
		if dist <= PURSUIT_RANGE and _open_ground_to(target):
			aim = goal
			# Brake early enough to stop STOP_AT short (about 5 m/s² of braking).
			want = CRUISE if target.is_driving() else clampf(sqrt(maxf(dist - STOP_AT, 0.0) * 6.0), 0.0, CRUISE)
			# Closing on a player on foot, never plough into another car (the other unit, traffic).
			if not target.is_driving() and _car_ahead():
				want = 0.0
				held_by_car = true
		else:
			_reroute_s -= delta
			if _reroute_s <= 0.0:
				_reroute_s = REROUTE_S
				_seen_from = _approach(goal)
				_no_view = _seen_from == goal
				_road_end = _nearest_lane_point(goal) if _no_view else Vector2.INF
				brain.set_route(LaneRoute.find(brain.graph, brain.lane, _seen_from))
			# Close but out of sight (behind a shop): drive on to the lane point that sees them, or with
			# none, pull up here; the officers walk.
			if dist <= GOOD_ENOUGH and not target.is_driving() and (_no_view or pos.distance_to(_seen_from) < VIEW_POINT_REACHED):
				want = 0.0
			# Out of sight and far from every road: pull up where the road comes nearest; the officers walk.
			elif _no_view and not target.is_driving() and pos.distance_to(_road_end) < VIEW_POINT_REACHED:
				want = 0.0
				held_by_car = true
		var speed := absf(car.forward_speed())
		# A car pulled over for the siren can stand in the way for good: then run too.
		_stalled_s = _stalled_s + delta if speed < 0.5 and (dist <= GOOD_ENOUGH or held_by_car) else 0.0
		var close_and_still := dist <= ARRIVED_WITHIN and speed < 0.5
		if _tries > 0 and pos.distance_to(_tries_from) > GOT_AWAY:
			_tries = 0
		var given_up := _tries >= GIVE_UP_TRIES and dist <= GIVE_UP_WITHIN
		if not arrived and not target.is_driving() and (close_and_still or _stalled_s >= STALLED_S or given_up):
			arrived = true
			arrived_at_target.emit()
	_unstick(delta, want)
	if _back_up_s > 0.0:
		car.set_controls(0.0, 0.8, -_last_steer, false)
		return
	if _swing_s > 0.0:
		var info: Dictionary = brain.graph.lanes[brain.lane]
		aim -= LaneGraph.right_of(info.dir) * info.offset * 2.0
	_drive(aim, want)


## A way to drive straight at the player: of three rays (centre and a metre either
## side) at least one is clear. A lamp post or a tree blocks one; a building, all.
func _open_ground_to(player: Player) -> bool:
	var eye := car.global_position + Vector3.UP * 1.0
	var side := car.global_basis.x
	for offset: float in [0.0, -1.0, 1.0]:
		if Officer.clear_line(car.get_world_3d(), eye + side * offset, player.chest() + side * offset):
			return true
	return false


## The lane point nearest `goal`, within PURSUIT_RANGE, from which the player can be
## seen: the nearest road may lie behind a block, and the far side of it is no use.
## `goal` itself when no such point exists.
func _approach(goal: Vector2) -> Vector2:
	var near: Array[Vector2] = []
	for info: Dictionary in brain.graph.lanes:
		for p: Vector2 in info.points:
			if p.distance_to(goal) <= PURSUIT_RANGE:
				near.append(p)
	near.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(goal) < b.distance_squared_to(goal))
	for p in near:
		if Officer.clear_line(car.get_world_3d(), Vector3(p.x, 1.0, p.y), target.chest()):
			return p
	return goal


func _nearest_lane_point(goal: Vector2) -> Vector2:
	var pts: PackedVector2Array = brain.graph.lanes[brain.graph.nearest_lane(goal)].points
	var best := pts[0]
	for k in range(pts.size() - 1):
		var q := Geometry2D.get_closest_point_to_segment(goal, pts[k], pts[k + 1])
		if q.distance_to(goal) < best.distance_to(goal):
			best = q
	return best


func _car_ahead() -> bool:
	var local := Vector3(0, 0.9, -car.spec.body.z / 2.0 - 4.0)
	_probe.transform = car.global_transform * Transform3D(Basis.IDENTITY, local)
	return not car.get_world_3d().direct_space_state.intersect_shape(_probe, 1).is_empty()


func _car_at_bumper() -> bool:
	var local := Vector3(0, 0.9, -car.spec.body.z / 2.0 - BUMPER_BOX.z / 2.0 + 0.2)
	_bumper.transform = car.global_transform * Transform3D(Basis.IDENTITY, local)
	return not car.get_world_3d().direct_space_state.intersect_shape(_bumper, 1).is_empty()


func _unstick(delta: float, want: float) -> void:
	_back_up_s = maxf(_back_up_s - delta, 0.0)
	_swing_s = maxf(_swing_s - delta, 0.0)
	var trying := want > 2.0 and not arrived and _back_up_s == 0.0
	_stuck_s = _stuck_s + delta if trying and absf(car.forward_speed()) < 1.0 else 0.0
	# A car at the bumper is being shoved along, which moves, so speed never shows it: back off
	# at once rather than push it down the road.
	if _stuck_s >= STUCK_AFTER or (trying and _car_at_bumper()):
		_stuck_s = 0.0
		if _tries == 0:
			_tries_from = Vector2(car.global_position.x, car.global_position.z)
		_tries += 1
		_back_up_s = BACK_UP_S
		_swing_s = BACK_UP_S + SWING_S


func _drive(aim: Vector2, want: float) -> void:
	var steer := car.steer_to(aim)
	_last_steer = steer
	var pedals := car.pedals_for(want)
	car.set_controls(pedals.x, pedals.y, steer, want == 0.0 and car.forward_speed() <= 0.3)
