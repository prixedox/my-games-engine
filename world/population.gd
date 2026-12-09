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
## The same for traffic, which reappears further off since cars are seen from further.
const TRAFFIC_FAR := 300.0
const TRAFFIC_TO := Vector2(120.0, 220.0)
## Recycling runs this often and moves at most this many townspeople and cars a round, so the
## streets keep up with a player driving fast and no one tick hitches.
const RECYCLE_EVERY_S := 0.25
const RECYCLE_WALKERS := 4
const RECYCLE_CARS := 2
## At the start and after a teleport the pool is placed this far from the player, on any side.
const SETTLE_TO := Vector2(10.0, 150.0)
const TRAFFIC_SETTLE_TO := Vector2(60.0, 220.0)
## Random spots tried against the density before a round gives up on placing someone.
const SPOT_TRIES := 16
## Spots further than this from the player are taken less often, in proportion to the distance:
## a ring's far side has far more pavement than its near side, and evenly spread a pool would
## leave the streets round the player thin.
const NEAR_WEIGHT := 30.0
## No one is placed closer than this to anyone already standing there.
const SPOT_CLEAR := 1.5
## Townspeople in view pose every frame up to FULL_POSE_RANGE from the player, at 30 a second
## to HALF_POSE_RANGE, and at 15 beyond; out of view, at 15 (their shadows may still show);
## checked every DETAIL_EVERY_S, often enough that someone turned into view is soon smooth.
const FULL_POSE_RANGE := 30.0
const HALF_POSE_RANGE := 70.0
const OUT_OF_VIEW_POSE_S := 1.0 / 15.0
const DETAIL_EVERY_S := 0.25
## Actor LOD, decided every DETAIL_EVERY_S. Townspeople further than WALKER_LIGHT_FROM from the
## player glide without physics (Pedestrian.go_light) and come back to it within WALKER_FULL_WITHIN,
## or within WALKER_FORCE_FULL even where they overlap someone; past NO_POSE_FROM, or out of the
## camera's view, they are not posed at all, and out of view not drawn either. Traffic does the same between CAR_LIGHT_FROM and CAR_FULL_WITHIN
## (TrafficDriver.go_light). A moving car from outside the pool (the player's, a police chase)
## brings anyone within its TOUCH distance back first, before it could hit them.
const WALKER_LIGHT_FROM := 50.0
const WALKER_FULL_WITHIN := 45.0
const WALKER_FORCE_FULL := 30.0
const NO_POSE_FROM := 120.0
const CAR_LIGHT_FROM := 80.0
const CAR_FULL_WITHIN := 70.0
const WALKER_TOUCH := 8.0
const CAR_TOUCH := 15.0
## Where a seller stands in a market stall's own frame: behind the counter, beside the crates.
const STALLHOLDER_SPOT := Vector3(0.8, 0, -0.2)

var pedestrians: Array[Pedestrian] = []
## Sellers standing behind the market stalls; they stay put until something scares them.
var stallholders: Array[Pedestrian] = []
var traffic: Array[Car] = []
var junction_locks := JunctionLocks.new()
## How busy a place is, xz -> 0..1: of the pool, only this share is out on the streets round the
## player, on spots picked with this weight; the rest are parked (hidden, physics off). Empty: 1.
var density: Callable

var _lanes: LaneGraph
var _walk_cells := CellIndex.new()
var _lane_cells := CellIndex.new()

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


## `player` keeps stuck traffic from being recycled where it can be seen. `pedestrians` and
## `traffic_count` size the pool (stallholders apart); `density` is described at its var.
## `pick_kind` (rng -> a CarSpecs kind) chooses each traffic car's model; empty cycles CarSpecs.KINDS.
## The PATROL slot is always a police car.
## Everyone starts round `layout.spawn`; those the density there does not want start anywhere.
static func spawn(layout: EstateLayout, walk: WalkGraph, lanes: LaneGraph, seed: int, cars: Node3D, player: Node3D, crime_log: CrimeLog = null, pedestrians := PEDESTRIANS, traffic_count := TRAFFIC, density := Callable(), pick_kind := Callable()) -> Population:
	var pop := Population.new()
	pop.name = "Population"
	pop._walk = walk
	pop._lanes = lanes
	pop._player = player
	pop._crime_log = crime_log
	pop.density = density
	pop._rng.seed = seed
	for i in walk.points.size():
		pop._walk_cells.add(walk.points[i], i)
	for lane in lanes.lanes.size():
		for p: Vector2 in lanes.lanes[lane].points:
			pop._lane_cells.add(p, lane)
	var rng := pop._rng
	var home := Vector2(layout.spawn.x, layout.spawn.z)
	var nodes := range(walk.points.size()).filter(func(i: int) -> bool: return walk.points[i].distance_to(home) >= CLEAR_OF_SPAWN)
	var round_home := pop._walk_spots(home, SETTLE_TO, Vector2.ZERO)
	var want := pop._wanted_near(home, pedestrians)
	var taken: Array[Vector2] = []
	for k in pedestrians:
		var spot := pop._pick_spot(round_home, taken, home) if k < want else {}
		if spot.is_empty():
			var node: int = nodes[rng.randi() % nodes.size()]
			taken.append(walk.points[node])
			pop._add_pedestrian(node)
		else:
			taken.append(spot.at)
			pop._place(pop._add_pedestrian(spot.from), spot)
	for prop: Dictionary in layout.props:
		if prop.kind == &"market_stall":
			pop._add_stallholder(prop)
	var order := range(lanes.lanes.size())
	for i in order.size():
		var j := rng.randi_range(i, order.size() - 1)
		var t: int = order[i]
		order[i] = order[j]
		order[j] = t
	# Lanes round the spawn first, so the traffic starts where the player is.
	var first: Array[int] = []
	var later: Array[int] = []
	for lane: int in order:
		var mid: Vector2 = lanes.lanes[lane].points[lanes.lanes[lane].points.size() / 2]
		if mid.distance_to(home) <= TRAFFIC_TO.y and pop._keeps(mid):
			first.append(lane)
		else:
			later.append(lane)
	var placed: Array[Vector2] = []
	for lane: int in first + later:
		if pop.traffic.size() == traffic_count:
			break
		var info: Dictionary = lanes.lanes[lane]
		var pts: PackedVector2Array = info.points
		var at := pts[pts.size() / 2]
		if placed.any(func(q: Vector2) -> bool: return q.distance_to(at) < TRAFFIC_GAP):
			continue
		var kind: StringName = CarSpecs.KINDS[pop.traffic.size() % CarSpecs.KINDS.size()] if pick_kind.is_null() else pick_kind.call(rng)
		# A patrol on its rounds; it hands out speeding tickets.
		var patrol := pop.traffic.size() == PATROL
		var car := CarBuilder.build_police(100 + pop.traffic.size()) if patrol else CarBuilder.build(kind, 100 + pop.traffic.size())
		car.name = "Traffic%d" % pop.traffic.size()
		car.position = Vector3(at.x, lanes.height_at(at) + WorldBuilder.PARKED_DROP, at.y)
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
		if _player != null:
			var here := _flat(_player.global_position)
			var look := _camera_look()
			recycle_walkers(here, RECYCLE_TO, look, RECYCLE_WALKERS)
			recycle_cars(here, TRAFFIC_TO, look, RECYCLE_CARS)


## Fewer poses for people far from the player, who cannot see them closely, or out of view;
## and the actor LOD (see WALKER_LIGHT_FROM).
func _set_detail() -> void:
	if _player == null:
		return
	var camera := get_viewport().get_camera_3d()
	var outsiders := _moving_outsiders()
	for p: Pedestrian in pedestrians + stallholders:
		if not is_instance_valid(p) or is_parked(p) or p.is_dead():
			continue
		var d := p.global_position.distance_to(_player.global_position)
		_walker_lod(p, d, _near_any(p.global_position, outsiders, WALKER_TOUCH))
		var seen := camera == null or camera.is_position_in_frustum(p.global_position + Vector3.UP)
		# A glider out of view is not drawn at all, nor skinned; it shows again when turned to.
		p.show_body(seen or not p.is_light())
		if p.is_light() and (d > NO_POSE_FROM or not seen):
			p.pose_every(INF)
		elif not seen:
			p.pose_every(OUT_OF_VIEW_POSE_S)
		else:
			p.pose_every(0.0 if d <= FULL_POSE_RANGE else (1.0 / 30.0 if d <= HALF_POSE_RANGE else 1.0 / 15.0))
	for car: Car in traffic:
		if not is_instance_valid(car) or car.parked:
			continue
		var driver: TrafficDriver = car.get_node_or_null("TrafficDriver")
		if driver == null:
			continue
		if not driver.is_physics_processing():
			# The game has taken the car over: it is the physics' again, and stays so.
			driver.go_full()
			continue
		var d := car.global_position.distance_to(_player.global_position)
		var touched := _near_any(car.global_position, outsiders, CAR_TOUCH)
		if driver.is_light():
			if d < CAR_FULL_WITHIN or touched:
				driver.go_full()
		elif d > CAR_LIGHT_FROM and not touched:
			driver.go_light()


func _walker_lod(p: Pedestrian, d: float, touched: bool) -> void:
	if p.is_light():
		if touched or d < WALKER_FORCE_FULL or (d < WALKER_FULL_WITHIN and not p.overlaps_someone()):
			p.go_full()
	elif d > WALKER_LIGHT_FROM and not touched and not (p.is_down() or p.is_fighting() or p.brain.is_fleeing()):
		p.go_light()


## Where the moving cars that are not this pool's traffic are: the player's, police, a game's own.
func _moving_outsiders() -> PackedVector3Array:
	var out := PackedVector3Array()
	for car: Car in get_tree().get_nodes_in_group(Car.GROUP):
		if not car.freeze and not car.sleeping and car.can_process() and not car in traffic:
			out.append(car.global_position)
	return out


static func _near_any(at: Vector3, spots: PackedVector3Array, radius: float) -> bool:
	for q in spots:
		if q.distance_to(at) < radius:
			return true
	return false


## How many of the pool out in the world are in each actor LOD:
## {walkers_full, walkers_light, cars_full, cars_light}. Parked and dead ones are not counted.
func actor_modes() -> Dictionary:
	var out := {walkers_full = 0, walkers_light = 0, cars_full = 0, cars_light = 0}
	for p: Pedestrian in pedestrians + stallholders:
		if is_instance_valid(p) and not is_parked(p) and not p.is_dead():
			out[&"walkers_light" if p.is_light() else &"walkers_full"] += 1
	for car: Car in traffic:
		var driver: TrafficDriver = car.get_node_or_null("TrafficDriver") if is_instance_valid(car) else null
		if driver and not car.parked:
			out[&"cars_light" if driver.is_light() else &"cars_full"] += 1
	return out


## Moves one far-off townsperson to a pavement near the player and behind the camera;
## false when nobody is that far or no spot fits.
func recycle_one() -> bool:
	return _player != null and recycle_walkers(_flat(_player.global_position), RECYCLE_TO, _camera_look(), 1) > 0


## Moves one far-off traffic car onto a lane nearer the player, behind the camera; false
## when none is that far or no lane there is free.
func recycle_car() -> bool:
	return _player != null and recycle_cars(_flat(_player.global_position), TRAFFIC_TO, _camera_look(), 1) > 0


## Pulls the whole pool round `xz` at once, on every side: after a teleport, when a few a round
## would leave the streets there empty for a while.
func refill_around(xz: Vector2) -> void:
	recycle_walkers(xz, SETTLE_TO, Vector2.ZERO, pedestrians.size())
	recycle_cars(xz, TRAFFIC_SETTLE_TO, Vector2.ZERO, traffic.size())


## Moves up to `most` townspeople who are far from `here`, or parked, to pavements `ring` metres
## from it on the far side of `look` (zero: any side), until as many are about as the density at
## `here` wants. Far ones left over are parked. Returns how many were moved.
func recycle_walkers(here: Vector2, ring: Vector2, look: Vector2, most: int) -> int:
	var far: Array[Pedestrian] = []
	var about := 0
	for p: Pedestrian in pedestrians:
		if p.is_dead():
			continue
		if is_parked(p) or _flat(p.global_position).distance_to(here) > RECYCLE_FAR:
			far.append(p)
		else:
			about += 1
	if far.is_empty():
		return 0
	var want := _wanted_near(here, pedestrians.size())
	var spots := _walk_spots(here, ring, look) if about < want else PackedInt32Array()
	var taken: Array[Vector2] = []
	for p: Pedestrian in pedestrians:
		if not p.is_dead() and not p in far:
			taken.append(_flat(p.global_position))
	var moved := 0
	for p in far:
		var spot := _pick_spot(spots, taken, here) if about < want and moved < most else {}
		if spot.is_empty():
			_park(p)
			continue
		_unpark(p)
		_place(p, spot)
		taken.append(spot.at)
		about += 1
		moved += 1
	return moved


## The same for traffic: up to `most` far or parked cars onto lanes `ring` metres from `here`.
## A carjacked car has lost its driver and is no longer the pool's.
func recycle_cars(here: Vector2, ring: Vector2, look: Vector2, most: int) -> int:
	var far: Array[Car] = []
	var about := 0
	var pool := 0
	for car: Car in traffic:
		# Wrecks are freed.
		if not is_instance_valid(car) or car.get_node_or_null("TrafficDriver") == null:
			continue
		pool += 1
		if car.parked or _flat(car.global_position).distance_to(here) > TRAFFIC_FAR:
			far.append(car)
		else:
			about += 1
	if far.is_empty():
		return 0
	var want := _wanted_near(here, pool)
	var lanes := _lanes_near(here, ring.y) if about < want else PackedInt32Array()
	var moved := 0
	for car in far:
		var driver: TrafficDriver = car.get_node("TrafficDriver")
		if about < want and moved < most and driver.respawn_near(here, ring, look, lanes, _keeps):
			_unpark_car(car)
			about += 1
			moved += 1
		else:
			_park_car(car, driver)
	return moved


## Whether `n` (a townsperson or traffic car of this pool) is parked out of the world.
static func is_parked(n: Node3D) -> bool:
	return n.process_mode == Node.PROCESS_MODE_DISABLED


func _park(p: Pedestrian) -> void:
	p.visible = false
	p.process_mode = Node.PROCESS_MODE_DISABLED


func _unpark(p: Pedestrian) -> void:
	p.visible = true
	p.process_mode = Node.PROCESS_MODE_INHERIT


func _park_car(car: Car, driver: TrafficDriver) -> void:
	driver.release_junction()
	car.parked = true
	car.visible = false
	car.process_mode = Node.PROCESS_MODE_DISABLED


func _unpark_car(car: Car) -> void:
	car.parked = false
	car.visible = true
	car.process_mode = Node.PROCESS_MODE_INHERIT


## How many of a pool of `pool` the density at `here` wants about.
func _wanted_near(here: Vector2, pool: int) -> int:
	return pool if density.is_null() else roundi(pool * clampf(density.call(here), 0.0, 1.0))


## A density roll for the spot `xz`: always true without a density.
func _keeps(xz: Vector2) -> bool:
	return density.is_null() or _rng.randf() < density.call(xz)


## A spot {from, to, at} on the walk graph: `at` on the first half of the edge from one of
## `nodes` to a neighbour `to`, as walk nodes lie metres apart and a crowd needs more places than
## that. The nearer to `centre` the likelier (NEAR_WEIGHT); it passes the density roll and is
## SPOT_CLEAR from everyone in `taken` (two walkers put in one spot fling each other apart).
## {} after SPOT_TRIES misses.
func _pick_spot(nodes: PackedInt32Array, taken: Array[Vector2], centre: Vector2) -> Dictionary:
	if nodes.is_empty():
		return {}
	for attempt in SPOT_TRIES:
		var node := nodes[_rng.randi() % nodes.size()]
		var options := _walk.neighbours[node]
		var to := options[_rng.randi() % options.size()] if not options.is_empty() else node
		var at := _walk.points[node].lerp(_walk.points[to], _rng.randf() * 0.5)
		if _rng.randf() * at.distance_to(centre) > NEAR_WEIGHT:
			continue
		if taken.any(func(q: Vector2) -> bool: return q.distance_to(at) < SPOT_CLEAR):
			continue
		if _keeps(at):
			return {from = node, to = to, at = at}
	return {}


## Stands `p` at `spot` (from _pick_spot), still, walking on towards its `to`.
func _place(p: Pedestrian, spot: Dictionary) -> void:
	# Local to this node, which stands at the origin: spawn places people before it is in the tree.
	p.position = Vector3(spot.at.x, _walk.height_at(spot.at) + GroundBuilder.KERB_HEIGHT + 0.05, spot.at.y)
	p.velocity = Vector3.ZERO
	p.brain = PedBrain.new(_walk, spot.from, _rng.randi())
	p.brain.previous = spot.from
	p.brain.target = spot.to


## Walk points `ring` metres from `here`, on the far side of `look` (zero: any side).
func _walk_spots(here: Vector2, ring: Vector2, look: Vector2) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in _walk_cells.near(here, ring.y):
		var to := _walk.points[i] - here
		var d := to.length()
		if d >= ring.x and d <= ring.y and to.dot(look) <= 0.0:
			out.append(i)
	return out


## Lanes with a point in a cell within `radius` of `here`, each once.
func _lanes_near(here: Vector2, radius: float) -> PackedInt32Array:
	var seen: Dictionary = {}
	for lane in _lane_cells.near(here, radius):
		seen[lane] = true
	return PackedInt32Array(seen.keys())


## Which way the camera looks, flat on the ground; zero without a camera.
func _camera_look() -> Vector2:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return Vector2.ZERO
	var f := -cam.global_basis.z
	return Vector2(f.x, f.z).normalized()


static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


## A loud noise at `at`: everyone within `radius` reacts.
func hear(at: Vector3, radius: float) -> void:
	for p in pedestrians + stallholders:
		if is_instance_valid(p) and not is_parked(p) and p.global_position.distance_to(at) <= radius:
			p.hold = false
			p.hear_gunshot(at)


func _add_pedestrian(node: int) -> Pedestrian:
	var p := Pedestrian.spawn(_walk, node, _rng.randi())
	p.crime_log = _crime_log
	p.onlooked = _player
	p.name = "Pedestrian%d" % _spawned
	_spawned += 1
	add_child(p)
	pedestrians.append(p)
	# The dead are removed after a while; someone new arrives out of the player's sight.
	p.tree_exiting.connect(_on_pedestrian_gone.bind(p))
	return p


## Someone behind the counter of market stall `prop`, facing the aisle.
func _add_stallholder(prop: Dictionary) -> void:
	var at := Vector3(prop.pos.x, 0, prop.pos.y) + STALLHOLDER_SPOT.rotated(Vector3.UP, prop.rot)
	at.y = _walk.height_at(Vector2(at.x, at.z))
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
