class_name PoliceDispatch
extends Node3D
## Keeps one police unit (car + two officers) per wanted star on the player's tail,
## tells the wanted level whether the police can see the player, and sends units
## away once the stars are gone.
##
## A unit's life: active (chasing) -> leaving (stars gone, car wrecked or stolen,
## or crew dead; officers stand down, siren off) -> removed (out of the player's way).

signal busted

const SPAWN_MIN_DISTANCE := 80.0
## Prefer spawn points this close; farther ones are only a fallback.
const SPAWN_PREFER_WITHIN := 200.0
const SPAWN_TRIES := 40
## Of this many free spawn points, the one with the shortest drive to the player wins.
const SPAWN_CANDIDATES := 6
const CAR_SIGHT_RANGE := 60.0
const REMOVE_BEYOND := 80.0
## Police this close (a car or an officer) are searching for the player.
const SEARCH_RANGE := 120.0

## {car: Car, driver: PoliceDriver, officers: Array[Officer], leaving: bool}
var units: Array[Dictionary] = []

var _cars: Node3D
var _lanes: LaneGraph
var _walk: WalkGraph
var _player: Player
var _wanted: Wanted
var _crime_log: CrimeLog
var _rng := RandomNumberGenerator.new()
var _spawned := 0
## Once police have been close during this wanted spell, getting away from them counts.
var _searched := false


func _init() -> void:
	name = "PoliceDispatch"


## `walk` lets officers run round buildings; without it they run straight at the player.
func setup(world_cars: Node3D, lanes: LaneGraph, player: Player, wanted: Wanted, crime_log: CrimeLog, walk: WalkGraph = null) -> void:
	_cars = world_cars
	_lanes = lanes
	_walk = walk
	_player = player
	_wanted = wanted
	_crime_log = crime_log
	_rng.seed = 1990
	_wanted.changed.connect(_on_wanted_changed)


func _on_wanted_changed(stars: int) -> void:
	if stars == 0:
		_searched = false


## Units still able to chase.
func active_units() -> int:
	return units.filter(_is_active).size()


func _is_active(unit: Dictionary) -> bool:
	if unit.leaving or not is_instance_valid(unit.car) or unit.car.is_wrecked():
		return false
	if not is_instance_valid(unit.driver) or unit.car.has_meta("stolen"):
		return false
	return unit.officers.any(func(o: Officer) -> bool: return not o.is_dead())


func _physics_process(delta: float) -> void:
	for unit in units:
		if not unit.leaving and not _is_active(unit):
			_send_away(unit)
	if _wanted.stars > 0 and _police_near():
		_searched = true
	_wanted.tick(delta, _police_see_player(), _searched)
	var active := units.filter(_is_active)
	while active.size() > _wanted.stars:
		_send_away(active.pop_back())
	while active.size() < _wanted.stars:
		var unit := _spawn_unit()
		if unit.is_empty():
			break
		active.append(unit)
	for unit in units.duplicate():
		_run(unit)


func _police_near() -> bool:
	for unit in units:
		if unit.leaving:
			continue
		if is_instance_valid(unit.car) and unit.car.global_position.distance_to(_player.global_position) <= SEARCH_RANGE:
			return true
		for o: Officer in unit.officers:
			if not o.is_in_car() and not o.is_dead() and o.global_position.distance_to(_player.global_position) <= SEARCH_RANGE:
				return true
	return false


func _police_see_player() -> bool:
	if _player.health.is_dead():
		return false
	for unit in units:
		if unit.leaving:
			continue
		for o: Officer in unit.officers:
			if o.sees(_player):
				return true
		var car: Car = unit.car
		var eye := car.global_position + Vector3.UP * 1.4
		if eye.distance_to(_player.chest()) <= CAR_SIGHT_RANGE and Officer.clear_line(get_world_3d(), eye, _player.chest()):
			return true
	return false


func _run(unit: Dictionary) -> void:
	if unit.leaving:
		if _can_remove(unit):
			_remove(unit)
		return
	var car: Car = unit.car
	var driver: PoliceDriver = unit.driver
	if not _player.is_driving():
		if driver.arrived:
			for k in unit.officers.size():
				var o: Officer = unit.officers[k]
				if o.is_in_car():
					var side := Car.LEFT if k == 0 else Car.RIGHT
					o.get_out(car.door_point(side) + Vector3.UP * 0.1)
					car.swing_door(side)
					o.chase(_player)
		return
	# The player drove off: everyone back in, the car gives chase again.
	for o: Officer in unit.officers:
		o.stand_down()
	if unit.officers.all(func(o: Officer) -> bool: return o.is_in_car() or o.is_dead()):
		driver.arrived = false


## Out of the player's way: the car (if it still drives) and every officer on foot are far.
func _can_remove(unit: Dictionary) -> bool:
	var far := func(n: Node3D) -> bool: return n.global_position.distance_to(_player.global_position) > REMOVE_BEYOND
	var car_ok: bool = not is_instance_valid(unit.car) or unit.car.is_wrecked() or unit.car.has_meta("stolen") or far.call(unit.car)
	var crew_ok: bool = unit.officers.all(func(o: Officer) -> bool: return o.is_dead() or o.is_in_car() or far.call(o))
	return car_ok and crew_ok


func _send_away(unit: Dictionary) -> void:
	unit.leaving = true
	if is_instance_valid(unit.car):
		unit.car.siren = false
	if is_instance_valid(unit.driver):
		unit.driver.leave()
	var car_gone: bool = not is_instance_valid(unit.car) or unit.car.is_wrecked() or unit.car.has_meta("stolen")
	for o: Officer in unit.officers:
		if car_gone:
			o.car = null
		o.stand_down()


## Frees what belongs to the unit; a wreck or a stolen car stays in the world. The dead
## are left to their corpse timer.
func _remove(unit: Dictionary) -> void:
	for o: Officer in unit.officers.duplicate():
		if not o.is_dead():
			o.queue_free()
	var car: Car = unit.car
	if is_instance_valid(car) and not car.is_wrecked() and not car.has_meta("stolen"):
		car.queue_free()
	units.erase(unit)


## A police car on a free lane point SPAWN_MIN_DISTANCE or more from the player,
## pointed along the lane with the shortest drive to them; {} if none is free.
func _spawn_unit() -> Dictionary:
	var target := Vector2(_player.global_position.x, _player.global_position.z)
	var best_at := Vector2.INF
	var best_lane := -1
	var best_len := INF
	var found := 0
	# In a city many times the size of SPAWN_PREFER_WITHIN, drawing from every lane point
	# would nearly always land far away; draw from the near ring first.
	var near := PackedVector2Array()
	for info: Dictionary in _lanes.lanes:
		for p: Vector2 in info.points:
			var d := p.distance_to(target)
			if d >= SPAWN_MIN_DISTANCE and d <= SPAWN_PREFER_WITHIN:
				near.append(p)
	for attempt in SPAWN_TRIES:
		if found == SPAWN_CANDIDATES:
			break
		var at: Vector2
		if not near.is_empty() and attempt < SPAWN_TRIES / 2:
			at = near[_rng.randi() % near.size()]
		else:
			var pts: PackedVector2Array = _lanes.lanes[_rng.randi() % _lanes.lanes.size()].points
			at = pts[_rng.randi() % pts.size()]
		if at.distance_to(target) < SPAWN_MIN_DISTANCE or not _free(at):
			continue
		found += 1
		var start := LaneRoute.best_start(_lanes, at, target, 4.0)
		var length := LaneRoute.length_to(_lanes, LaneRoute.find(_lanes, start, target), at, target)
		if at.distance_to(target) > SPAWN_PREFER_WITHIN:
			length += 10000.0
		if length < best_len:
			best_at = at
			best_lane = start
			best_len = length
	if best_lane < 0:
		return {}
	var info: Dictionary = _lanes.lanes[best_lane]
	var car := CarBuilder.build_police(_spawned)
	car.name = "Police%d" % _spawned
	car.position = Vector3(best_at.x, _lanes.height_at(best_at) + WorldBuilder.PARKED_DROP, best_at.y)
	car.rotation.y = atan2(-info.dir.x, -info.dir.y)
	_cars.add_child(car)
	var driver := PoliceDriver.attach(car, _lanes, best_lane, _player)
	var officers: Array[Officer] = []
	var unit := {car = car, driver = driver, officers = officers, leaving = false}
	for k in 2:
		# Officer k rides in the front seat on side k, drawn there while aboard.
		car.seat(BodyMesh.build_officer(_spawned * 2 + k), Car.LEFT if k == 0 else Car.RIGHT)
		var o := Officer.spawn(_spawned * 2 + k, _crime_log, _wanted)
		o.car = car
		o.walk = _walk
		add_child(o)
		o.global_position = car.global_position
		o.arrested.connect(func(_p: Player) -> void: busted.emit())
		# A freed corpse must not linger in the unit.
		o.tree_exiting.connect(officers.erase.bind(o))
		officers.append(o)
	_spawned += 1
	units.append(unit)
	return unit


func _free(at: Vector2) -> bool:
	var box := BoxShape3D.new()
	box.size = Vector3(4, 2, 6)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.collision_mask = Layers.VEHICLES | Layers.BODIES
	q.transform = Transform3D(Basis.IDENTITY, Vector3(at.x, 1.0, at.y))
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _process(_delta: float) -> void:
	# Officers riding along stay with their car.
	for unit in units:
		if not is_instance_valid(unit.car):
			continue
		for o: Officer in unit.officers:
			if o.is_in_car():
				o.global_position = unit.car.global_position
		if unit.car.has_meta("stolen"):
			continue
		for k in 2:
			var body: BodyMesh = unit.car.seated(Car.LEFT if k == 0 else Car.RIGHT)
			if body:
				body.visible = k < unit.officers.size() and unit.officers[k].is_in_car()
