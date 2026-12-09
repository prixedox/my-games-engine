class_name TrafficDriver
extends Node
## Drives one Car along LaneGraph lanes through Car.set_controls, like a player
## would: steers at a point ahead, holds the brain's target speed, and stops for
## anything in a box ahead of the bonnet.

const LOOKAHEAD := 8.0
## Long enough to stop from cruise speed before the bumper reaches what it saw.
const SENSE_SIZE := Vector3(2.0, 1.2, 10.0)
const RESUME_AFTER := 0.5
## Cars blocking each other in a loop this long: the lowest instance id in the loop pushes on.
const DEADLOCK_AFTER := 3.0
const MAX_CHAIN := 8
const IGNORE_FOR := 2.0
const STUCK_SPEED := 0.5
const ONCOMING_DOT := -0.5
## An oncoming car is only ignored when it is at least this far into the other lane.
const ONCOMING_LATERAL := 1.0
## Stuck behind a car nobody is driving this long: overtake it through the other lane.
const PASS_AFTER := 3.0
const PASS_CLEARANCE := 6.0
const PASS_SPEED := 4.0
## Standing still this long, out of the player's sight, the car is moved to a free lane
## elsewhere: the safety net for any jam the rules above cannot clear.
const RESPAWN_AFTER := 20.0
const RESPAWN_CLEAR_OF := 60.0
const RESPAWN_TRIES := 24
## A police car with its siren on this close behind: pull over to the kerb and wait.
const YIELD_RANGE := 25.0
const PULL_OVER_SPEED := 2.5
const YIELD_CREEP_S := 3.0
## Room needed behind the car being overtaken to swing out round it.
const PASS_GAP := 5.0
## Backing up without moving this long (a car close behind): swing out from where it stands.
const BACK_UP_STALL_S := 1.0
## Wait here for the junction to be free, and let it go once this far past its centre.
const STOP_LINE := 9.0
## Braking assumed when asking for a junction early enough to stop short of it if refused.
const BRAKING := 4.0
const CLEAR_OF_JUNCTION := 12.0
## A parked car whose side stays this far clear of this car's path along the lane is no obstacle.
const PARKED_CLEARANCE := 0.2
## Facing this far (radians) off its lane, at a dead end or after a spin, the car turns round:
## forward on full lock, back the other way, until it faces within TURN_ROUND_DONE of the lane.
const TURN_ROUND_ANGLE := 1.75
const TURN_ROUND_DONE := 0.5
const TURN_ROUND_SPEED := 2.5
## How close the bumper leading the turn may come to the road's edge before it goes the other way.
const TURN_ROUND_MARGIN := 0.8
## Two cars stuck nose to nose: the one further out of its lane reverses this long to make room.
const BACK_OFF_S := 2.0
## A bus waits this long at each stop, halting with its front door (this far behind the nose) by it.
const STOP_WAIT_S := 8.0
const STOP_DOOR_BACK := 1.2
## A stop counts when it stands this far or less to the right of the lane (on the kerb beside it).
const STOP_SIDE_REACH := 8.0
## A loaded bus brakes gently into a stop; one that overshoots by less than its length still stops.
const STOP_BRAKING := 1.5
## A light car (see go_light) looks for what is ahead this often, speeds up and brakes this hard,
## and turns as on a circle of this radius.
const LIGHT_SENSE_EVERY_S := 0.25
const LIGHT_ACCEL := 2.5
const LIGHT_BRAKE := 6.0
const LIGHT_TURN_RADIUS := 6.0

var brain: TrafficBrain
var car: Car
## Seconds spent crawling with nothing in the way.
var stuck_s := 0.0
## Seconds below crawling speed for any reason: waiting, queuing or stuck (the soak watches this).
var standstill_s := 0.0
var blocked_by: Object

var locks: JunctionLocks
## Usually the player: stuck traffic is only recycled when this far from it. Null means anywhere.
var keep_clear_of: Node3D
## The junction this car holds, or -1.
var holding := -1

## The driverless car being overtaken, and the lane point to pass before moving back.
var _passing: Car
var _pass_end := Vector2.ZERO
var _behind_still_s := 0.0
var _yield_s := 0.0
var _backing_up := false
var _back_up_stall_s := 0.0
var _clear_s := 0.0
var _mutual_s := 0.0
var _ignore_s := 0.0
var _probe := PhysicsShapeQueryParameters3D.new()
var _rng := RandomNumberGenerator.new()
## The body this driver put behind the wheel.
var _body: BodyMesh
var _turning_round := false
var _turn_backing := false
## +1 turning round to the left, -1 to the right.
var _turn_side := 1.0
var _back_off_s := 0.0
## Bus stops: the car halts beside each one it passes on its right (see STOP_WAIT_S); empty for none.
var stops := PackedVector2Array()
var _stop_wait_s := 0.0
var _last_stop := -1
## Moved along the lane without physics (see go_light), at _light_speed, its origin _ride above
## the road.
var _light := false
var _light_speed := 0.0
var _ride := 0.0
var _light_sense_s := 0.0


static func attach(target: Car, graph: LaneGraph, lane: int, seed: int, junction_locks: JunctionLocks, driver: BodyMesh = null) -> TrafficDriver:
	var d := TrafficDriver.new()
	d.name = "TrafficDriver"
	d.car = target
	d.locks = junction_locks
	d.brain = TrafficBrain.new(graph, lane, seed)
	d._rng.seed = seed
	target.occupied = true
	target.set_meta("traffic", true)
	target.add_child(d)
	# Built from the same seed a carjack gives the pedestrian it pulls out.
	d._body = driver if driver else BodyMesh.build(target.get_instance_id())
	target.seat(d._body, Car.LEFT)
	return d


## `car` as a bus: placed at the start of the round through `waypoints` (LaneRoute.loop), driving it
## for ever and waiting at each of `stops`. Null after a push_error when no round is found.
static func attach_bus(target: Car, graph: LaneGraph, waypoints: PackedVector2Array, bus_stops: PackedVector2Array, seed: int, junction_locks: JunctionLocks) -> TrafficDriver:
	var round_trip := LaneRoute.loop(graph, waypoints)
	if round_trip.is_empty():
		push_error("TrafficDriver.attach_bus: no round of lanes through %s" % waypoints)
		return null
	var info: Dictionary = graph.lanes[round_trip[0]]
	var at: Vector2 = info.points[0]
	target.global_transform = Transform3D(Basis(Vector3.UP, atan2(-info.dir.x, -info.dir.y)), Vector3(at.x, graph.height_at(at) + WorldBuilder.PARKED_DROP, at.y))
	var d := attach(target, graph, round_trip[0], seed, junction_locks)
	d.brain.set_loop(round_trip)
	d.stops = bus_stops
	return d


func _init() -> void:
	var box := BoxShape3D.new()
	box.size = SENSE_SIZE
	_probe.shape = box
	_probe.collision_mask = Layers.VEHICLES | Layers.BODIES


func _ready() -> void:
	_probe.exclude = [car.get_rid()]


## Far from the player: the car is frozen and moved along its lane at the brain's
## speeds, still taking junctions in turn and stopping behind what is ahead, but with no wheels,
## springs or collisions to simulate. go_full hands it back to the physics at its speed.
func go_light() -> void:
	if _light or car.is_wrecked():
		return
	var pos := Vector2(car.global_position.x, car.global_position.z)
	# Measured where it stands, settled on its wheels; a car still dropping onto the road counts as
	# standing on it.
	_ride = clampf(car.global_position.y - brain.graph.height_at(pos), 0.0, WorldBuilder.PARKED_DROP + 1.0)
	_light_speed = maxf(car.forward_speed(), 0.0)
	_light = true
	_passing = null
	_backing_up = false
	_turning_round = false
	_back_off_s = 0.0
	car.set_controls(0.0, 0.0, 0.0, false)
	# Kinematic would suit a moved body, but a kinematic VehicleBody3D turns its wheels to NaN.
	car.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	car.freeze = true
	car.linear_velocity = -car.global_basis.z * _light_speed


func go_full() -> void:
	if not _light:
		return
	_light = false
	car.freeze = false
	car.launch(-car.global_basis.z * _light_speed)


func is_light() -> bool:
	return _light


func _physics_process(delta: float) -> void:
	if car.is_wrecked():
		go_full()
		# A wreck must not keep the junction it died in.
		if holding >= 0:
			locks.release(holding, self)
			holding = -1
		set_physics_process(false)
		return
	if _light:
		_glide(delta)
		return
	var pos := Vector2(car.global_position.x, car.global_position.z)
	var target := brain.steer_point(pos, LOOKAHEAD)
	if _turn_round(pos, target, delta):
		return
	if _back_off_s > 0.0:
		_back_off_s -= delta
		# The pedal brakes, then reverses once the car has stopped.
		car.set_controls(0.0, 1.0, 0.0, false)
		return
	var lane_dir: Vector2 = brain.graph.lanes[brain.lane].dir
	if _passing:
		if (pos - _pass_end).dot(lane_dir) > 0.0:
			_passing = null
		else:
			target -= LaneGraph.right_of(lane_dir) * brain.graph.lanes[brain.lane].offset * 2.0
	var want := minf(brain.target_speed(pos), _stop_speed(pos, delta))
	if _siren_behind():
		# Creep over to the kerb (steering needs the wheels turning), then stop there.
		var info: Dictionary = brain.graph.lanes[brain.lane]
		var right := LaneGraph.right_of(info.dir)
		var over: float = maxf(info.width / 2.0 - info.offset - 1.0, 0.3)
		var lane_line := Geometry2D.get_closest_point_to_segment(pos, info.points[0], info.points[info.points.size() - 1])
		target += right * over
		_yield_s += delta
		var still_moving_over := (pos - lane_line).dot(right) < over - 0.3 and _yield_s < YIELD_CREEP_S
		want = PULL_OVER_SPEED if still_moving_over else 0.0
	else:
		_yield_s = 0.0
	var steer := car.steer_to(target)
	var waiting_turn := not _right_of_way(pos)
	if waiting_turn:
		want = 0.0
	blocked_by = _sense()
	var oncoming := blocked_by as Car
	if _passing and oncoming and (-oncoming.global_basis.z).dot(-car.global_basis.z) < ONCOMING_DOT:
		# A car coming the other way fills the lane this one swung out into: go back and wait.
		_passing = null
		blocked_by = _sense()
	_watch_for_pass(delta, pos, lane_dir)
	if _passing and blocked_by == null:
		want = minf(want, PASS_SPEED)
	_ignore_s = maxf(_ignore_s - delta, 0.0)
	if blocked_by and _ignore_s <= 0.0:
		_clear_s = 0.0
		_watch_deadlock(delta)
		if _ignore_s <= 0.0:
			want = 0.0
	else:
		_mutual_s = 0.0
		_clear_s += delta
		if _clear_s < RESUME_AFTER:
			want = 0.0
	var speed := car.forward_speed()
	if _backing_up:
		var gap := _gap_to(_passing)
		_back_up_stall_s = _back_up_stall_s + delta if absf(speed) < STUCK_SPEED else 0.0
		if gap >= PASS_GAP or _passing == null or _back_up_stall_s > BACK_UP_STALL_S:
			_backing_up = false
			_back_up_stall_s = 0.0
		else:
			car.set_controls(0.0, 0.6, 0.0, false)
			standstill_s = 0.0 if absf(speed) >= STUCK_SPEED else standstill_s + delta
			return
	var throttle := 1.0 if speed < want - 0.5 else 0.0
	var brake := 0.0
	if want == 0.0 and speed > 0.3:
		brake = 1.0
	elif speed > want + 1.0:
		brake = 1.0
	# Holding the pedal at a standstill would reverse; a waiting car holds the handbrake instead.
	car.set_controls(throttle, brake, steer, want == 0.0 and speed <= 0.3)
	if speed < STUCK_SPEED and blocked_by == null and not waiting_turn and _clear_s >= RESUME_AFTER:
		stuck_s += delta
	else:
		stuck_s = 0.0
	standstill_s = standstill_s + delta if absf(speed) < STUCK_SPEED else 0.0
	if standstill_s > RESPAWN_AFTER and _out_of_sight(car.global_position):
		_respawn()


## The light drive: toward the brain's steering point at the speed it and the rules allow.
func _glide(delta: float) -> void:
	var pos := Vector2(car.global_position.x, car.global_position.z)
	var target := brain.steer_point(pos, LOOKAHEAD)
	var want := minf(brain.target_speed(pos), _stop_speed(pos, delta))
	if not _right_of_way(pos):
		want = 0.0
	_light_sense_s -= delta
	if _light_sense_s <= 0.0:
		_light_sense_s = LIGHT_SENSE_EVERY_S
		blocked_by = _sense()
	_ignore_s = maxf(_ignore_s - delta, 0.0)
	if blocked_by and _ignore_s <= 0.0:
		_watch_deadlock(delta)
		if _ignore_s <= 0.0:
			want = 0.0
	else:
		_mutual_s = 0.0
	_light_speed = move_toward(_light_speed, want, (LIGHT_ACCEL if want > _light_speed else LIGHT_BRAKE) * delta)
	var heading := Vector2(-car.global_basis.z.x, -car.global_basis.z.z).normalized()
	var to := target - pos
	if to.length() > 0.1:
		var most := maxf(_light_speed, 1.0) / LIGHT_TURN_RADIUS * delta
		heading = heading.rotated(clampf(heading.angle_to(to), -most, most))
	pos += heading * _light_speed * delta
	car.global_transform = Transform3D(Basis(Vector3.UP, atan2(-heading.x, -heading.y)), Vector3(pos.x, brain.graph.height_at(pos) + _ride, pos.y))
	# The frozen body does not move by it, but whoever asks how fast the car goes (a door, a
	# walker it might knock over) gets the truth.
	car.linear_velocity = Vector3(heading.x, 0.0, heading.y) * _light_speed
	standstill_s = standstill_s + delta if _light_speed < STUCK_SPEED else 0.0
	if standstill_s > RESPAWN_AFTER and _out_of_sight(car.global_position):
		_respawn()


## Forward speed, the light drive's own while the physics is off.
func _speed() -> float:
	return _light_speed if _light else car.forward_speed()


## The speed that halts the car at the next bus stop ahead on its right, 0 while waiting there,
## INF with no stop to heed.
func _stop_speed(pos: Vector2, delta: float) -> float:
	if _stop_wait_s > 0.0:
		_stop_wait_s -= delta
		return 0.0
	var dir: Vector2 = brain.graph.lanes[brain.lane].dir
	var right := LaneGraph.right_of(dir)
	var door: float = car.spec.body.z / 2.0 - STOP_DOOR_BACK
	var want := INF
	for i in stops.size():
		var rel := stops[i] - pos
		if i == _last_stop:
			if rel.length() > car.spec.body.z * 2.0:
				_last_stop = -1
			continue
		var side := rel.dot(right)
		var to_go := rel.dot(dir) - door
		if side < 0.0 or side > STOP_SIDE_REACH or to_go < -car.spec.body.z:
			continue
		if to_go < 0.5 and _speed() < STUCK_SPEED:
			_last_stop = i
			_stop_wait_s = STOP_WAIT_S
			return 0.0
		want = minf(want, sqrt(2.0 * STOP_BRAKING * maxf(to_go, 0.0)))
	return want


## A police car on a chase (siren on, driver not yet at the player), close behind
## this car and heading the same way. A parked or arrived police car is no reason to stop.
func _siren_behind() -> bool:
	var fwd := -car.global_basis.z
	for node in car.get_parent().get_children():
		var other := node as Car
		if other == null or other == car or not other.siren:
			continue
		var pursuer: PoliceDriver = other.get_node_or_null("PoliceDriver")
		if pursuer == null or pursuer.arrived or (-other.global_basis.z).dot(fwd) <= 0.5:
			continue
		var rel := other.global_position - car.global_position
		if rel.length() <= YIELD_RANGE and rel.dot(fwd) < 0.0:
			return true
	return false


func _out_of_sight(p: Vector3) -> bool:
	return keep_clear_of == null or keep_clear_of.global_position.distance_to(p) > RESPAWN_CLEAR_OF


## Moves the car to the middle of a random lane that is free and out of sight, upright and still.
func _respawn() -> void:
	_move_to_lane(_out_of_sight, PackedInt32Array(range(brain.graph.lanes.size())))


## Moves the car onto a free point of one of `lanes` between `range` metres from `here`, on the
## far side of the direction `look` (zero: any side), out of the player's sight and passing
## `keep` (spot xz -> bool); false when no such point is free.
func respawn_near(here: Vector2, range: Vector2, look: Vector2, lanes: PackedInt32Array, keep: Callable) -> bool:
	return _move_to_lane(func(spot: Vector3) -> bool:
		var to := Vector2(spot.x, spot.z) - here
		return to.length() >= range.x and to.length() <= range.y and to.dot(look) <= 0.0 and _out_of_sight(spot) and keep.call(Vector2(spot.x, spot.z)), lanes)


## Lets go of the junction this car holds, so a car taken off the road blocks nobody.
func release_junction() -> void:
	if holding >= 0:
		locks.release(holding, self)
		holding = -1


## Puts the car upright and still on a free point of one of `lanes` that `accept`s, away from
## the lane ends where junctions are; false when none is free.
func _move_to_lane(accept: Callable, lanes: PackedInt32Array) -> bool:
	var graph := brain.graph
	var spots: Array[Vector2i] = []
	for lane in lanes:
		var pts: PackedVector2Array = graph.lanes[lane].points
		for i in range(2, pts.size() - 2):
			if accept.call(_on_lane(lane, i)):
				spots.append(Vector2i(lane, i))
	if spots.is_empty():
		return false
	var box := BoxShape3D.new()
	box.size = car.spec.body + Vector3(1, 0.5, 2)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.collision_mask = Layers.VEHICLES | Layers.BODIES
	q.exclude = [car.get_rid()]
	for attempt in RESPAWN_TRIES:
		var pick: Vector2i = spots[_rng.randi() % spots.size()]
		var info: Dictionary = graph.lanes[pick.x]
		var spot := _on_lane(pick.x, pick.y)
		q.transform = Transform3D(Basis.IDENTITY, spot + Vector3.UP * box.size.y / 2.0)
		if not car.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
			continue
		release_junction()
		car.global_transform = Transform3D(Basis(Vector3.UP, atan2(-info.dir.x, -info.dir.y)), spot)
		car.angular_velocity = Vector3.ZERO
		car.launch(Vector3.ZERO)
		_light_speed = 0.0
		brain = TrafficBrain.new(graph, pick.x, _rng.randi())
		_passing = null
		_backing_up = false
		_turning_round = false
		_back_off_s = 0.0
		standstill_s = 0.0
		stuck_s = 0.0
		return true
	return false


## Turns the car round when it faces away from its lane, as at a dead end, where the road is
## narrower than the car's turning circle: forward on full lock until the nose nears the road's
## edge, then back on opposite lock until the tail does. False when the car faces its lane.
func _turn_round(pos: Vector2, target: Vector2, delta: float) -> bool:
	var info: Dictionary = brain.graph.lanes[brain.lane]
	var fwd := Vector2(-car.global_basis.z.x, -car.global_basis.z.z).normalized()
	var off := absf(fwd.angle_to(info.dir))
	if not _turning_round:
		if off < TURN_ROUND_ANGLE:
			return false
		_turning_round = true
		_turn_backing = false
		# Towards the side the lane lies on: steering at a point behind the car could pick either.
		var car_right := Vector2(car.global_basis.x.x, car.global_basis.x.z)
		_turn_side = -1.0 if (target - pos).dot(car_right) > 0.0 else 1.0
	elif off < TURN_ROUND_DONE:
		_turning_round = false
		return false
	var right := LaneGraph.right_of(info.dir)
	var centre: Vector2 = Geometry2D.get_closest_point_to_segment(pos, info.points[0], info.points[info.points.size() - 1]) - right * info.offset
	var edge: float = info.width / 2.0 - TURN_ROUND_MARGIN
	var reach: float = car.spec.body.z / 2.0
	if not _turn_backing and absf((pos + fwd * reach - centre).dot(right)) > edge:
		_turn_backing = true
	elif _turn_backing and absf((pos - fwd * reach - centre).dot(right)) > edge:
		_turn_backing = false
	var speed := car.forward_speed()
	if _turn_backing:
		# The pedal brakes, then reverses once the car has stopped.
		car.set_controls(0.0, 0.0 if speed < -TURN_ROUND_SPEED else 1.0, -_turn_side, false)
	else:
		# The throttle also brakes the car rolling back from the last reverse.
		car.set_controls(1.0 if speed < TURN_ROUND_SPEED else 0.0, 1.0 if speed > TURN_ROUND_SPEED + 1.0 else 0.0, _turn_side, false)
	standstill_s = standstill_s + delta if absf(speed) < STUCK_SPEED else 0.0
	if standstill_s > RESPAWN_AFTER and _out_of_sight(car.global_position):
		_respawn()
	return true


func _on_lane(lane: int, point: int) -> Vector3:
	var at: Vector2 = brain.graph.lanes[lane].points[point]
	return Vector3(at.x, brain.graph.height_at(at) + WorldBuilder.PARKED_DROP, at.y)


## Starts an overtake once this car has sat behind a stationary, driverless car long enough.
func _watch_for_pass(delta: float, pos: Vector2, lane_dir: Vector2) -> void:
	var other := blocked_by as Car
	if _passing or other == null or not _is_driverless(other) or other.linear_velocity.length() > STUCK_SPEED:
		_behind_still_s = 0.0
		return
	_behind_still_s += delta
	if _behind_still_s < PASS_AFTER:
		return
	_passing = other
	var there := Vector2(other.global_position.x, other.global_position.z)
	var ahead: float = (there - pos).dot(lane_dir) + other.spec.body.z / 2.0 + car.spec.body.z / 2.0 + PASS_CLEARANCE
	_pass_end = pos + lane_dir * ahead
	_behind_still_s = 0.0
	_backing_up = _gap_to(other) < PASS_GAP
	blocked_by = _sense()


## Bumper-to-bumper distance to `other` along this car's heading.
func _gap_to(other: Car) -> float:
	if other == null:
		return INF
	var along := (other.global_position - car.global_position).dot(-car.global_basis.z)
	return along - car.spec.body.z / 2.0 - other.spec.body.z / 2.0


static func _is_driverless(other: Car) -> bool:
	var d: TrafficDriver = other.get_node_or_null("TrafficDriver")
	return other.is_wrecked() or (d == null and not other.occupied)


## Claims the junction ahead near the stop line and lets go of the one behind;
## false while another car holds the junction this car must cross.
func _right_of_way(pos: Vector2) -> bool:
	var graph := brain.graph
	if holding >= 0 and graph.junction_of(brain.lane) != holding and _clear_of(holding, pos):
		locks.release(holding, self)
		holding = -1
	var pts: PackedVector2Array = graph.lanes[brain.lane].points
	# Asked for only at the stop line, a car going straight on at cruise speed slid past the
	# lane end when refused, onto the next lane, and crossed without the junction.
	var speed := maxf(_speed(), 0.0)
	if pos.distance_to(pts[pts.size() - 1]) > STOP_LINE + speed * speed / (2.0 * BRAKING):
		return true
	var ahead := graph.junction_of(brain.lane)
	if ahead < 0:
		# A bend, no junction: nothing to claim.
		return true
	if holding >= 0 and holding != ahead:
		# Still clearing the last junction; take the next one when free of it.
		return locks.claim(ahead, self) and _swap_hold(ahead)
	if locks.claim(ahead, self):
		holding = ahead
		return true
	return false


## Far from the junction's middle, or with the tail past the start of the lane leading out of it:
## a car stopped just beyond a junction must not keep the cars it left there waiting.
func _clear_of(junction: int, pos: Vector2) -> bool:
	if pos.distance_to(brain.graph.junction_centre(junction)) > CLEAR_OF_JUNCTION:
		return true
	var info: Dictionary = brain.graph.lanes[brain.lane]
	return (pos - (info.points[0] as Vector2)).dot(info.dir) > car.spec.body.z / 2.0


func _swap_hold(junction: int) -> bool:
	locks.release(holding, self)
	holding = junction
	return true


func _exit_tree() -> void:
	# Pulled out (a carjack) while light, the car must not stay frozen.
	go_full()
	if holding >= 0:
		locks.release(holding, self)
		holding = -1
	# A carjacker may already sit there.
	if car.seated(Car.LEFT) == _body:
		car.unseat(Car.LEFT)


func _sense() -> Object:
	var half_len: float = car.spec.body.z / 2.0
	var local := Vector3(0, CarBuilder.CLEARANCE + SENSE_SIZE.y / 2.0, -half_len - SENSE_SIZE.z / 2.0)
	_probe.transform = car.global_transform * Transform3D(Basis.IDENTITY, local)
	_probe.exclude = [car.get_rid(), _passing.get_rid()] if _passing else [car.get_rid()]
	var fwd := -car.global_basis.z
	var right := car.global_basis.x
	for hit in car.get_world_3d().direct_space_state.intersect_shape(_probe, 4):
		var other := hit.collider as Car
		# Oncoming traffic driving in the other lane never blocks this one, unless overtaking into it.
		if other and not _passing and _is_passing_by(other, fwd, right):
			continue
		if other and _is_beside_lane(other):
			continue
		if hit.collider is CharacterBody3D and _is_on_pavement(hit.collider.global_position):
			continue
		return hit.collider
	return null


## Someone standing wholly off the carriageway beside this car's lane: the car never drives there,
## so they are no reason to wait, even when the look-ahead box swings over the kerb (a car left
## angled after a turn or a pass). Past either end of the lane, in a junction, people always count.
func _is_on_pavement(at: Vector3) -> bool:
	var info: Dictionary = brain.graph.lanes[brain.lane]
	var start: Vector2 = info.points[0]
	var end: Vector2 = info.points[info.points.size() - 1]
	var rel := Vector2(at.x, at.z) - start
	var along := rel.dot(info.dir)
	if along < 0.0 or along > (end - start).dot(info.dir):
		return false
	# The lane runs `offset` right of the road's centre line.
	var from_centre: float = rel.dot(LaneGraph.right_of(info.dir)) + info.offset
	return absf(from_centre) > info.width / 2.0 + Player.RADIUS


## A still, driverless car (parked at the kerb) whose side stays clear, across the lane, both of
## the lane and of where this car is now, which strays from the lane after a turn.
func _is_beside_lane(other: Car) -> bool:
	if not _is_driverless(other) or other.linear_velocity.length() > STUCK_SPEED:
		return false
	var info: Dictionary = brain.graph.lanes[brain.lane]
	var right := LaneGraph.right_of(info.dir)
	var lane_start: Vector2 = info.points[0]
	var parked_across := (Vector2(other.global_position.x, other.global_position.z) - lane_start).dot(right)
	var car_across := (Vector2(car.global_position.x, car.global_position.z) - lane_start).dot(right)
	var apart := minf(absf(parked_across), absf(parked_across - car_across))
	return apart - other.spec.body.x / 2.0 > car.spec.body.x / 2.0 + PARKED_CLEARANCE


## Facing this car from the other lane (moving or waiting at its stop line): never in the way.
## A car facing this one inside this car's own lane is an obstacle. Left of this car or left of its
## lane both count, as a car still angled from a turn sees the other lane's cars ahead.
func _is_passing_by(other: Car, fwd: Vector3, right: Vector3) -> bool:
	var oncoming := (-other.global_basis.z).dot(fwd) < ONCOMING_DOT
	var lateral := (other.global_position - car.global_position).dot(right)
	var info: Dictionary = brain.graph.lanes[brain.lane]
	var lane_start: Vector2 = info.points[0]
	var across := (Vector2(other.global_position.x, other.global_position.z) - lane_start).dot(LaneGraph.right_of(info.dir))
	return oncoming and minf(lateral, across) < -ONCOMING_LATERAL


func _watch_deadlock(delta: float) -> void:
	var loop := _blocking_loop()
	if loop.is_empty():
		_mutual_s = 0.0
		return
	_mutual_s += delta
	if _mutual_s < DEADLOCK_AFTER:
		return
	var other := loop[0]
	var head_on := loop.size() == 1 and (-other.global_basis.z).dot(-car.global_basis.z) < ONCOMING_DOT
	if head_on:
		# Pushing on cannot clear a car that faces this one; whoever strayed from its lane backs off.
		var them: TrafficDriver = other.get_node("TrafficDriver")
		if _off_lane() >= them._off_lane():
			_back_off_s = BACK_OFF_S
	elif _should_push(loop):
		_ignore_s = IGNORE_FOR
	_mutual_s = 0.0


## Metres between the car and the line of its lane.
func _off_lane() -> float:
	var info: Dictionary = brain.graph.lanes[brain.lane]
	var pos := Vector2(car.global_position.x, car.global_position.z)
	return pos.distance_to(Geometry2D.get_closest_point_to_segment(pos, info.points[0], info.points[info.points.size() - 1]))


## The car holding a junction goes first; with no holder in the loop, the lowest id does.
func _should_push(loop: Array[Car]) -> bool:
	if holding >= 0:
		return true
	var lowest := car.get_instance_id()
	for c in loop:
		var d: TrafficDriver = c.get_node("TrafficDriver")
		if d.holding >= 0:
			return false
		lowest = mini(lowest, c.get_instance_id())
	return lowest == car.get_instance_id()


## The traffic cars in a waiting loop that comes back to this car, or [] if none.
func _blocking_loop() -> Array[Car]:
	var loop: Array[Car] = []
	var current: Object = blocked_by
	for i in MAX_CHAIN:
		# Another driver's blocked_by is from its last frame: the car it names may be freed since.
		if not is_instance_valid(current):
			return []
		var other := current as Car
		if other == null:
			return []
		if other == car:
			return loop
		var driver: TrafficDriver = other.get_node_or_null("TrafficDriver")
		if driver == null:
			return []
		loop.append(other)
		current = driver.blocked_by
	return []
