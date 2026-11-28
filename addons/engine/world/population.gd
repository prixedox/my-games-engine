class_name Population
extends Node3D
## The estate's townspeople and ambient traffic. Pedestrians live under this node;
## traffic cars go into the world's Cars node so the player can carjack them.

const PEDESTRIANS := 32
const TRAFFIC := 9
## Which traffic car is the police patrol: a lidovka slot, as police cars are lidovkas, so
## the mix of kinds on the road stays the same.
const PATROL := 6
const CLEAR_OF_SPAWN := 25.0
const TRAFFIC_GAP := 30.0
## Replacements for the dead appear at least this far from the player.
const REFILL_CLEAR_OF := 60.0
## Townspeople this far from the player are moved to a pavement nearer, out of the camera's
## view, so the streets around the player stay alive without more people in the city.
const RECYCLE_FAR := 220.0
const RECYCLE_TO := Vector2(70.0, 150.0)
const RECYCLE_EVERY_S := 2.0
## The same for traffic, which reappears further off since cars are seen from further.
const TRAFFIC_FAR := 300.0
const TRAFFIC_TO := Vector2(120.0, 220.0)
## Townspeople in view pose every frame up to FULL_POSE_RANGE from the player, at 30 a second
## to HALF_POSE_RANGE, and at 15 beyond; out of view, at 15 (their shadows may still show);
## checked every DETAIL_EVERY_S, often enough that someone turned into view is soon smooth.
const FULL_POSE_RANGE := 30.0
const HALF_POSE_RANGE := 70.0
const OUT_OF_VIEW_POSE_S := 1.0 / 15.0
const DETAIL_EVERY_S := 0.25
## Where a seller stands in a market stall's own frame: behind the counter, beside the crates.
const STALLHOLDER_SPOT := Vector3(0.8, 0, -0.2)

var pedestrians: Array[Pedestrian] = []
## Sellers standing behind the market stalls; they stay put until something scares them.
var stallholders: Array[Pedestrian] = []
var traffic: Array[Car] = []
var junction_locks := JunctionLocks.new()

var _walk: WalkGraph
var _player: Node3D
var _crime_log: CrimeLog
var _rng := RandomNumberGenerator.new()
var _spawned := 0
var _recycle_s := 0.0
var _detail_s := 0.0
## While the player is wanted the streets are left as they are: cars and people moved in
## around a chase would box in the police.
var wanted: Wanted


## `player` keeps stuck traffic from being recycled where it can be seen. `pedestrians` is how many
## townspeople walk the streets, stallholders apart.
static func spawn(layout: EstateLayout, walk: WalkGraph, lanes: LaneGraph, seed: int, cars: Node3D, player: Node3D, crime_log: CrimeLog = null, pedestrians := PEDESTRIANS) -> Population:
	var pop := Population.new()
	pop.name = "Population"
	pop._walk = walk
	pop._player = player
	pop._crime_log = crime_log
	pop._rng.seed = seed
	var rng := pop._rng
	var home := Vector2(layout.spawn.x, layout.spawn.z)
	var nodes := range(walk.points.size()).filter(func(i: int) -> bool: return walk.points[i].distance_to(home) >= CLEAR_OF_SPAWN)
	for k in pedestrians:
		pop._add_pedestrian(nodes[rng.randi() % nodes.size()])
	for prop: Dictionary in layout.props:
		if prop.kind == &"market_stall":
			pop._add_stallholder(prop)
	var order := range(lanes.lanes.size())
	for i in order.size():
		var j := rng.randi_range(i, order.size() - 1)
		var t: int = order[i]
		order[i] = order[j]
		order[j] = t
	var placed: Array[Vector2] = []
	for lane: int in order:
		if pop.traffic.size() == TRAFFIC:
			break
		var info: Dictionary = lanes.lanes[lane]
		var pts: PackedVector2Array = info.points
		var at := pts[pts.size() / 2]
		if placed.any(func(q: Vector2) -> bool: return q.distance_to(at) < TRAFFIC_GAP):
			continue
		var kind: StringName = CarSpecs.KINDS[pop.traffic.size() % CarSpecs.KINDS.size()]
		# A patrol on its rounds; it hands out speeding tickets.
		var patrol := pop.traffic.size() == PATROL
		var car := CarBuilder.build_police(100 + pop.traffic.size()) if patrol else CarBuilder.build(kind, 100 + pop.traffic.size())
		car.name = "Traffic%d" % pop.traffic.size()
		car.position = Vector3(at.x, WorldBuilder.PARKED_DROP, at.y)
		car.rotation.y = atan2(-info.dir.x, -info.dir.y)
		cars.add_child(car)
		var officer := BodyMesh.build_officer(100 + pop.traffic.size()) if patrol else null
		TrafficDriver.attach(car, lanes, lane, rng.randi(), pop.junction_locks, officer).keep_clear_of = player
		pop.traffic.append(car)
		placed.append(at)
	return pop


func _physics_process(delta: float) -> void:
	_detail_s -= delta
	if _detail_s <= 0.0:
		_detail_s = DETAIL_EVERY_S
		_set_detail()
	_recycle_s += delta
	if _recycle_s >= RECYCLE_EVERY_S and (wanted == null or wanted.stars == 0):
		_recycle_s = 0.0
		recycle_one()
		recycle_car()


## Fewer poses for people far from the player, who cannot see them closely, or out of view.
func _set_detail() -> void:
	if _player == null:
		return
	var camera := get_viewport().get_camera_3d()
	for p: Pedestrian in pedestrians + stallholders:
		if not is_instance_valid(p):
			continue
		var d := p.global_position.distance_to(_player.global_position)
		var seen := camera == null or camera.is_position_in_frustum(p.global_position + Vector3.UP)
		if not seen:
			p.pose_every(OUT_OF_VIEW_POSE_S)
		else:
			p.pose_every(0.0 if d <= FULL_POSE_RANGE else (1.0 / 30.0 if d <= HALF_POSE_RANGE else 1.0 / 15.0))


## Moves one far-off townsperson to a pavement near the player and behind the camera;
## false when nobody is that far or no spot fits.
func recycle_one() -> bool:
	if _player == null:
		return false
	var here := Vector2(_player.global_position.x, _player.global_position.z)
	for p: Pedestrian in pedestrians:
		if p.is_dead() or Vector2(p.global_position.x, p.global_position.z).distance_to(here) <= RECYCLE_FAR:
			continue
		var node := _node_out_of_view(here)
		if node < 0:
			return false
		var at := _walk.points[node]
		p.global_position = Vector3(at.x, GroundBuilder.KERB_HEIGHT + 0.05, at.y)
		p.velocity = Vector3.ZERO
		p.brain = PedBrain.new(_walk, node, _rng.randi())
		return true
	return false


## Moves one far-off traffic car onto a lane nearer the player, behind the camera; false
## when none is that far or no lane there is free.
func recycle_car() -> bool:
	if _player == null:
		return false
	var here := Vector2(_player.global_position.x, _player.global_position.z)
	for car: Car in traffic:
		# Wrecks are freed, and a carjacked car has lost its driver.
		if not is_instance_valid(car):
			continue
		var driver := car.get_node_or_null("TrafficDriver") as TrafficDriver
		if driver == null or Vector2(car.global_position.x, car.global_position.z).distance_to(here) <= TRAFFIC_FAR:
			continue
		return driver.respawn_near(here, TRAFFIC_TO, _camera_look())
	return false


## Which way the camera looks, flat on the ground; zero without a camera.
func _camera_look() -> Vector2:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return Vector2.ZERO
	var f := -cam.global_basis.z
	return Vector2(f.x, f.z).normalized()


func _node_out_of_view(here: Vector2) -> int:
	var look := _camera_look()
	var fits: Array[int] = []
	for i in _walk.points.size():
		var to := _walk.points[i] - here
		var d := to.length()
		if d >= RECYCLE_TO.x and d <= RECYCLE_TO.y and to.dot(look) <= 0.0:
			fits.append(i)
	return fits[_rng.randi() % fits.size()] if not fits.is_empty() else -1


## A loud noise at `at`: everyone within `radius` reacts.
func hear(at: Vector3, radius: float) -> void:
	for p in pedestrians + stallholders:
		if is_instance_valid(p) and p.global_position.distance_to(at) <= radius:
			p.hold = false
			p.hear_gunshot(at)


func _add_pedestrian(node: int) -> void:
	var p := Pedestrian.spawn(_walk, node, _rng.randi())
	p.crime_log = _crime_log
	p.onlooked = _player
	p.name = "Pedestrian%d" % _spawned
	_spawned += 1
	add_child(p)
	pedestrians.append(p)
	# The dead are removed after a while; someone new arrives out of the player's sight.
	p.tree_exiting.connect(_on_pedestrian_gone.bind(p))


## Someone behind the counter of market stall `prop`, facing the aisle.
func _add_stallholder(prop: Dictionary) -> void:
	var at := Vector3(prop.pos.x, 0, prop.pos.y) + STALLHOLDER_SPOT.rotated(Vector3.UP, prop.rot)
	var p := Pedestrian.spawn(_walk, _walk.nearest(Vector2(at.x, at.z)), _rng.randi())
	p.crime_log = _crime_log
	p.onlooked = _player
	p.hold = true
	p.name = "Stallholder%d" % stallholders.size()
	p.position = at + Vector3.UP * 0.05
	add_child(p)
	# A body's front is its -Z; the counter is on the stall's +Z side.
	p.face(prop.rot + PI)
	stallholders.append(p)


func _on_pedestrian_gone(p: Pedestrian) -> void:
	pedestrians.erase(p)
	if is_queued_for_deletion() or not is_inside_tree():
		return
	var far := range(_walk.points.size()).filter(func(i: int) -> bool:
		var at := Vector3(_walk.points[i].x, 0, _walk.points[i].y)
		return _player == null or at.distance_to(_player.global_position * Vector3(1, 0, 1)) >= REFILL_CLEAR_OF)
	if not far.is_empty():
		_add_pedestrian.call_deferred(far[_rng.randi() % far.size()])
