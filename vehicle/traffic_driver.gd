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
## Wait here for the junction to be free, and let it go once this far past its centre.
const STOP_LINE := 9.0
const CLEAR_OF_JUNCTION := 12.0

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
var _clear_s := 0.0
var _mutual_s := 0.0
var _ignore_s := 0.0
var _probe := PhysicsShapeQueryParameters3D.new()
var _rng := RandomNumberGenerator.new()
## The body this driver put behind the wheel.
var _body: BodyMesh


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


func _init() -> void:
	var box := BoxShape3D.new()
	box.size = SENSE_SIZE
	_probe.shape = box
	_probe.collision_mask = Layers.VEHICLES | Layers.BODIES


func _ready() -> void:
	_probe.exclude = [car.get_rid()]


func _physics_process(delta: float) -> void:
	if car.is_wrecked():
		# A wreck must not keep the junction it died in.
		if holding >= 0:
			locks.release(holding, self)
			holding = -1
		set_physics_process(false)
		return
	var pos := Vector2(car.global_position.x, car.global_position.z)
	var target := brain.steer_point(pos, LOOKAHEAD)
	var lane_dir: Vector2 = brain.graph.lanes[brain.lane].dir
	if _passing:
		if (pos - _pass_end).dot(lane_dir) > 0.0:
			_passing = null
		else:
			target -= LaneGraph.right_of(lane_dir) * brain.graph.lanes[brain.lane].width / 2.0
	var want := brain.target_speed(pos)
	if _siren_behind():
		# Creep over to the kerb (steering needs the wheels turning), then stop there.
		var info: Dictionary = brain.graph.lanes[brain.lane]
		var right := LaneGraph.right_of(info.dir)
		var over: float = maxf(info.width / 4.0 - 1.0, 0.3)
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
		if gap >= PASS_GAP or _passing == null:
			_backing_up = false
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
	_move_to_lane(_out_of_sight)


## Moves the car onto a free lane between `range` metres from `here`, on the far side of
## the direction `look`, out of the player's sight; false when no such lane is free.
func respawn_near(here: Vector2, range: Vector2, look: Vector2) -> bool:
	return _move_to_lane(func(spot: Vector3) -> bool:
		var to := Vector2(spot.x, spot.z) - here
		return to.length() >= range.x and to.length() <= range.y and to.dot(look) <= 0.0 and _out_of_sight(spot))


## Puts the car upright and still on a free lane point that `accept`s, away from the lane
## ends where junctions are; false when none is free.
func _move_to_lane(accept: Callable) -> bool:
	var graph := brain.graph
	var spots: Array[Vector2i] = []
	for lane in graph.lanes.size():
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
		if holding >= 0:
			locks.release(holding, self)
			holding = -1
		car.global_transform = Transform3D(Basis(Vector3.UP, atan2(-info.dir.x, -info.dir.y)), spot)
		car.angular_velocity = Vector3.ZERO
		car.launch(Vector3.ZERO)
		brain = TrafficBrain.new(graph, pick.x, _rng.randi())
		_passing = null
		_backing_up = false
		standstill_s = 0.0
		stuck_s = 0.0
		return true
	return false


func _on_lane(lane: int, point: int) -> Vector3:
	var at: Vector2 = brain.graph.lanes[lane].points[point]
	return Vector3(at.x, WorldBuilder.PARKED_DROP, at.y)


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
	if holding >= 0 and pos.distance_to(graph.junction_centre(holding)) > CLEAR_OF_JUNCTION and graph.junction_of(brain.lane) != holding:
		locks.release(holding, self)
		holding = -1
	var pts: PackedVector2Array = graph.lanes[brain.lane].points
	if pos.distance_to(pts[pts.size() - 1]) > STOP_LINE:
		return true
	var ahead := graph.junction_of(brain.lane)
	if holding >= 0 and holding != ahead:
		# Still clearing the last junction; take the next one when free of it.
		return locks.claim(ahead, self) and _swap_hold(ahead)
	if locks.claim(ahead, self):
		holding = ahead
		return true
	return false


func _swap_hold(junction: int) -> bool:
	locks.release(holding, self)
	holding = junction
	return true


func _exit_tree() -> void:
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
		return hit.collider
	return null


## Facing this car from the other lane (moving or waiting at its stop line): never in the way.
## A car facing this one inside this car's own lane is an obstacle.
func _is_passing_by(other: Car, fwd: Vector3, right: Vector3) -> bool:
	var oncoming := (-other.global_basis.z).dot(fwd) < ONCOMING_DOT
	var lateral := (other.global_position - car.global_position).dot(right)
	return oncoming and lateral < -ONCOMING_LATERAL


func _watch_deadlock(delta: float) -> void:
	var loop := _blocking_loop()
	if loop.is_empty():
		_mutual_s = 0.0
		return
	_mutual_s += delta
	if _mutual_s < DEADLOCK_AFTER:
		return
	if _should_push(loop):
		_ignore_s = IGNORE_FOR
	_mutual_s = 0.0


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
