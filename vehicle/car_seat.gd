class_name CarSeat
extends Node
## Getting into and out of cars. On foot, `use` takes the nearest standing car
## within reach of a door; driving, `use` gets out on the first free side.

signal entered(car: Car)
signal exited(car: Car)
signal carjacked(car: Car, driver: Pedestrian)

const ENTER_REACH := 2.0
const MAX_ENTER_SPEED := 2.0
const CHASE_HEIGHT := 1.4
const CHASE_ARM := 6.5
const EXIT_END_GAP := 0.8
## Diving out of a moving car: health lost per m/s over MAX_ENTER_SPEED, the share of
## the car's speed the body keeps, and how far out from the door it lands.
const BAIL_DAMAGE_PER_MS := 1.2
const BAIL_KEEP := 0.35
const BAIL_GAP := 0.6
## A crash this sharp (change in speed, m/s) throws the rider off a motorbike, over the bars, keeping
## this share of the speed it had.
const THROW_OFF_DV := 6.0
const THROW_KEEP := 0.6
## The one real headlight in the game, on the player's car after dark (others fake a pool).
const BEAM_ENERGY := 14.0
const BEAM_RANGE := 30.0
const BEAM_ANGLE := 30.0

## The car being driven, or null on foot.
var car: Car

var _player: Player
var _camera: FollowCamera
var _cars: Node3D
var _walk: WalkGraph
var _crime_log: CrimeLog
var _beam: SpotLight3D


## `walk_graph` lets carjacked drivers walk off; without it they simply vanish.
func setup(player: Player, camera: FollowCamera, cars: Node3D, walk_graph: WalkGraph = null, crime_log: CrimeLog = null) -> void:
	_player = player
	_camera = camera
	_cars = cars
	_walk = walk_graph
	_crime_log = crime_log


## Returns true while E belongs to something else (a mission's talk prompt), so walking
## up to someone standing by a car talks to them instead of taking the car.
var e_claimed: Callable


func use() -> void:
	if _player.health.is_dead():
		return
	if car:
		_try_exit()
	elif not (e_claimed.is_valid() and e_claimed.call()):
		_try_enter()


func _physics_process(_delta: float) -> void:
	if _player.health.is_dead():
		# A dead driver's foot comes off the pedal and the handbrake goes on.
		if car:
			car.set_controls(0, 0, 0, true)
		return
	if Input.is_action_just_pressed("use"):
		use()
	if car == null:
		return
	car.set_controls(
		Input.get_action_strength("move_forward"),
		Input.get_action_strength("move_back"),
		Input.get_action_strength("move_left") - Input.get_action_strength("move_right"),
		Input.is_action_pressed("handbrake"))
	_player.global_position = car.global_position
	_beam.light_energy = BEAM_ENERGY * NightLights.level()
	_beam.visible = _beam.light_energy > 0.0 and not car.is_wrecked()


func _try_enter() -> void:
	var best: Car = null
	var best_d := ENTER_REACH
	var best_side := Car.LEFT
	for c: Car in _cars.get_children():
		if c.is_wrecked() or c.linear_velocity.length() > MAX_ENTER_SPEED:
			continue
		for side: int in [Car.LEFT, Car.RIGHT]:
			var d := _flat_distance(_player.global_position, c.door_point(side))
			if d <= best_d:
				best = c
				best_d = d
				best_side = side
	if best == null:
		return
	car = best
	if CarSpecs.is_bike(car.spec):
		car.crashed.connect(_on_bike_crash)
	_player.set_driving(true)
	if car.has_meta("traffic"):
		_carjack(car)
	if car.has_meta("police") and not car.has_meta("stolen"):
		_steal_police_car(car)
	# A scripted driver (a chase, a story car) stops steering once the player has the wheel.
	var scripted := car.get_node_or_null("StoryDriver")
	if scripted:
		scripted.queue_free()
	car.swing_door(best_side)
	car.seat(BodyMesh.build(Player.BODY_SEED), Car.LEFT)
	_add_beam(car)
	car.occupied = true
	_camera.follow(car)
	_camera.set_profile(CHASE_HEIGHT, CHASE_ARM)
	_camera.auto_align = true
	entered.emit(car)


func _add_beam(to: Car) -> void:
	_beam = SpotLight3D.new()
	_beam.name = "Headlights"
	_beam.shadow_enabled = false
	_beam.spot_range = BEAM_RANGE
	_beam.spot_angle = BEAM_ANGLE
	_beam.light_color = CarParts.HEAD_LENS
	_beam.visible = false
	to.add_child(_beam)
	_beam.position = Vector3(0, CarBuilder.CLEARANCE + 0.4, -to.spec.body.z / 2.0)
	# Aimed a little down so the brightest light lands on the road ahead.
	_beam.rotation.x = deg_to_rad(-10.0)


## The police car is the player's now: no more driver, no siren, and a serious crime.
func _steal_police_car(taken: Car) -> void:
	var driver: PoliceDriver = taken.get_node_or_null("PoliceDriver")
	if driver:
		driver.queue_free()
	taken.siren = false
	taken.set_meta("stolen", true)
	taken.unseat(Car.RIGHT)
	if _crime_log:
		_crime_log.report(Wanted.Crime.POLICE_CAR, taken.global_position)


## The traffic driver is pulled out and runs off; the player takes the wheel.
func _carjack(taken: Car) -> void:
	var driver: TrafficDriver = taken.get_node_or_null("TrafficDriver")
	if driver:
		driver.queue_free()
	taken.remove_meta("traffic")
	if _crime_log:
		_crime_log.report(Wanted.Crime.CARJACK, taken.global_position)
	if _walk == null:
		return
	for spot in _exit_spots(taken):
		if _is_free(taken, spot):
			var ped := Pedestrian.spawn(_walk, _walk.nearest(Vector2(spot.x, spot.z)), taken.get_instance_id())
			_cars.get_parent().add_child(ped)
			ped.global_position = spot + Vector3.UP * 0.02
			ped.flee_from(_player.global_position)
			carjacked.emit(taken, ped)
			return


func _try_exit() -> void:
	if car.linear_velocity.length() > MAX_ENTER_SPEED:
		_bail()
		return
	var spots := _exit_spots(car)
	for i in spots.size():
		if _is_free(car, spots[i]):
			# The first two spots are the doors; the others are climbed out to.
			if i < 2:
				car.swing_door(Car.LEFT if i == 0 else Car.RIGHT)
			_leave(spots[i])
			return


## Out of a moving car through a free door, rolling on the road; the car runs on empty.
func _bail() -> void:
	for side: int in [Car.LEFT, Car.RIGHT]:
		var out := car.global_basis.x * (-1.0 if side == Car.LEFT else 1.0)
		var spot := _floor_under(car.door_point(side) + out * BAIL_GAP)
		if not _is_free(car, spot):
			continue
		var speed := car.linear_velocity.length()
		var slide := Vector3(car.linear_velocity.x, 0, car.linear_velocity.z) * BAIL_KEEP + out * 2.0
		car.swing_door(side)
		_leave(spot)
		_player.take_damage((speed - MAX_ENTER_SPEED) * BAIL_DAMAGE_PER_MS, null)
		_player.tumble(slide)
		return


func _on_bike_crash(delta_v: float) -> void:
	if car == null or delta_v < THROW_OFF_DV:
		return
	var was := car.velocity_before_hit()
	var ahead := -car.global_basis.z
	for p: Vector3 in [car.global_position + ahead * (car.spec.body.z / 2.0 + BAIL_GAP), car.door_point(Car.LEFT), car.door_point(Car.RIGHT)]:
		var spot := _floor_under(p)
		if _is_free(car, spot):
			_leave(spot)
			_player.take_damage(delta_v * BAIL_DAMAGE_PER_MS, null)
			_player.tumble(Vector3(was.x, 0, was.z) * THROW_KEEP)
			return


## Out of the car no matter what (the player died), straight to `to`: never next to
## the car, where a capsule switching collision back on would shove it.
func force_exit(to: Vector3) -> void:
	if car:
		_leave(to)


func _leave(spot: Vector3) -> void:
	var left := car
	if car.crashed.is_connected(_on_bike_crash):
		car.crashed.disconnect(_on_bike_crash)
	car.set_controls(0, 0, 0, false)
	car.unseat(Car.LEFT)
	if is_instance_valid(_beam):
		_beam.queue_free()
	car.occupied = false
	car = null
	_player.set_driving(false)
	_player.teleport(spot + Vector3.UP * 0.02)
	_camera.follow(_player)
	_camera.set_profile(FollowCamera.TARGET_HEIGHT, FollowCamera.ARM_LENGTH)
	_camera.auto_align = false
	exited.emit(left)


## Where the player can stand after getting out, in order of preference: driver's door,
## passenger door, past the bonnet, past the boot, and the roof so a boxed-in car never traps.
func _exit_spots(from: Car) -> Array[Vector3]:
	var body: Vector3 = from.spec.body
	var ground: Array[Vector3] = [
		from.door_point(Car.LEFT),
		from.door_point(Car.RIGHT),
		from.global_transform * Vector3(0, 0, -body.z / 2.0 - EXIT_END_GAP),
		from.global_transform * Vector3(0, 0, body.z / 2.0 + EXIT_END_GAP),
	]
	var spots: Array[Vector3] = []
	for p in ground:
		spots.append(_floor_under(p))
	var roof_y: float = CarBuilder.CLEARANCE + body.y + from.spec.cabin.y + 0.1
	spots.append(from.global_transform * Vector3(0, roof_y, from.spec.cabin_offset))
	return spots


## `p` moved onto whatever world surface is under it (a kerb, the road), within step reach.
func _floor_under(p: Vector3) -> Vector3:
	var from := p + Vector3.UP * Player.STEP_HEIGHT
	var q := PhysicsRayQueryParameters3D.create(from, p + Vector3.DOWN * 1.0, Layers.WORLD)
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if not hit.is_empty() else p


## True when a standing player fits with their feet at `spot`, clear of the world and other cars.
func _is_free(from: Car, spot: Vector3) -> bool:
	var capsule := CapsuleShape3D.new()
	capsule.height = Player.HEIGHT
	capsule.radius = Player.RADIUS
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = capsule
	q.transform = Transform3D(Basis.IDENTITY, spot + Vector3.UP * (0.05 + Player.HEIGHT / 2.0))
	q.collision_mask = Layers.WORLD | Layers.VEHICLES
	q.exclude = [from.get_rid()]
	return _player.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
