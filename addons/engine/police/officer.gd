class_name Officer
extends CharacterBody3D
## A police officer. Rides in a police car until told to get out, then chases the
## player: arrests at one star, shoots at two. Walks back and boards when stood down.

signal arrested(player: Player)
signal died

enum State { IN_CAR, CHASE, RETURN, DEAD }

const SIGHT_RANGE := 60.0
const SIGHT_HALF_ANGLE_DEG := 80.0
const EYE := Vector3(0, 1.6, 0)
const ARREST_REACH := 1.2
const ARREST_HOLD_S := 1.0
const SHOOT_RANGE := 30.0
const SHOOT_KEEP := 20.0
const SHOT_DAMAGE := 8.0
## Base chance to hit, falling by 1 % per metre.
const HIT_CHANCE := 0.45
const SHOT_EVERY := 1.1
const BOARD_REACH := 2.5
const CORPSE_TIME := 30.0
const REPATH_S := 2.0
## Walk points tried, nearest the player first, for one that sees them.
const SIGHT_TRIES := 24

var state := State.IN_CAR
var health := Health.new()
## Shots taken so far (tests check no officer shoots from inside a car).
var shots_fired := 0
var car: Car
## Pavements and paths to run along when buildings stand between officer and player.
var walk: WalkGraph

var _player: Player
var _crime_log: CrimeLog
var _wanted: Wanted
var _body: BodyMesh
var _gun: Node3D
var _shape: CollisionShape3D
var _rng := RandomNumberGenerator.new()
var _arrest_s := 0.0
var _shot_s := 0.0
var _path := PackedVector2Array()
var _repath_s := 0.0


static func spawn(seed: int, crime_log: CrimeLog, wanted: Wanted) -> Officer:
	var o := Officer.new()
	o._crime_log = crime_log
	o._wanted = wanted
	o._rng.seed = seed
	o._body = BodyMesh.build_officer(seed)
	o._body.held = &"pistol"
	o.add_child(o._body)
	# Holstered (hidden) until drawn to shoot; same grip as the player's.
	o._gun = WeaponMeshes.held(&"pistol")
	o._gun.position = Vector3(0, -0.07, 0)
	o._gun.rotation.x = -PI / 2.0
	o._gun.visible = false
	o._body.right_hand().add_child(o._gun)
	return o


func _init() -> void:
	name = "Officer"
	floor_snap_length = 0.3
	_shape = CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.height = Player.HEIGHT
	capsule.radius = Player.RADIUS
	_shape.shape = capsule
	_shape.position.y = Player.HEIGHT / 2.0
	add_child(_shape)
	_ride()


## Steps out at `at` (beside the car), solid and visible.
## Collision comes on two physics frames after the move: a body that becomes solid
## where it was riding (inside the car) would sweep out and fling the car away.
func get_out(at: Vector3) -> void:
	visible = true
	global_position = at
	reset_physics_interpolation()
	velocity = Vector3.ZERO
	state = State.RETURN if _player == null else State.CHASE
	_arrest_s = 0.0
	await get_tree().physics_frame
	await get_tree().physics_frame
	if state != State.IN_CAR and state != State.DEAD:
		collision_layer = Layers.BODIES
		collision_mask = Layers.WORLD | Layers.BODIES | Layers.VEHICLES


func chase(player: Player) -> void:
	_player = player
	if state != State.IN_CAR and state != State.DEAD:
		state = State.CHASE


## Stop chasing and walk back to the car.
func stand_down() -> void:
	_player = null
	if state == State.CHASE:
		state = State.RETURN


func is_in_car() -> bool:
	return state == State.IN_CAR


func is_dead() -> bool:
	return state == State.DEAD


func face(point: Vector3) -> void:
	var to := (point - global_position) * Vector3(1, 0, 1)
	if to.length() > 0.01:
		_body.rotation.y = atan2(-to.x, -to.z)


## In range, in front, and nothing solid between the eyes and the player's chest.
func sees(player: Player) -> bool:
	if state == State.IN_CAR or state == State.DEAD:
		return false
	var eye := global_position + EYE
	var to := player.chest() - eye
	if to.length() > SIGHT_RANGE:
		return false
	var fwd := -_body.global_basis.z
	var flat := Vector3(to.x, 0, to.z).normalized()
	if rad_to_deg(fwd.angle_to(flat)) > SIGHT_HALF_ANGLE_DEG:
		return false
	return clear_line(get_world_3d(), eye, player.chest())


static func clear_line(world: World3D, from: Vector3, to: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD)
	return world.direct_space_state.intersect_ray(q).is_empty()


func take_damage(amount: float, from: Node3D) -> void:
	if state == State.DEAD:
		return
	health.damage(amount)
	if _crime_log and from is Player:
		_crime_log.report(Wanted.Crime.ASSAULT_OFFICER, global_position)
	if health.is_dead():
		_die()
	else:
		_body.flinch(from.global_position if from else global_position - _body.global_basis.z)


func _ride() -> void:
	visible = false
	collision_layer = 0
	collision_mask = 0
	state = State.IN_CAR


func _die() -> void:
	state = State.DEAD
	collision_layer = 0
	collision_mask = Layers.WORLD
	_body.fall()
	died.emit()
	get_tree().create_timer(CORPSE_TIME, false, true).timeout.connect(queue_free)


func _physics_process(delta: float) -> void:
	_shot_s = maxf(_shot_s - delta, 0.0)
	_draw(false)
	match state:
		State.CHASE:
			_chase(delta)
		State.RETURN:
			_return(delta)
		_:
			return


func _chase(delta: float) -> void:
	if _player == null or not is_instance_valid(_player) or _player.health.is_dead() or _player.is_driving():
		stand_down()
		return
	var to := (_player.global_position - global_position) * Vector3(1, 0, 1)
	var dist := to.length()
	var in_view := clear_line(get_world_3d(), global_position + EYE, _player.chest())
	if not in_view and walk:
		_follow_path(delta)
		return
	face(_player.global_position)
	if _wanted.stars >= 2:
		var can_shoot := dist <= SHOOT_RANGE and sees(_player)
		_draw(can_shoot)
		_move(to.normalized() if dist > SHOOT_KEEP or not can_shoot else Vector3.ZERO, delta)
		if can_shoot and _shot_s <= 0.0:
			_shoot()
		return
	_move(to.normalized() if dist > ARREST_REACH else Vector3.ZERO, delta)
	if dist <= ARREST_REACH and _wanted.stars >= 1:
		_arrest_s += delta
		if _arrest_s >= ARREST_HOLD_S:
			_arrest_s = 0.0
			arrested.emit(_player)
	else:
		_arrest_s = 0.0


## Runs along the walk graph toward the player while they are out of view.
func _follow_path(delta: float) -> void:
	_repath_s -= delta
	var here := Vector2(global_position.x, global_position.z)
	if _repath_s <= 0.0 or _path.is_empty():
		_repath_s = REPATH_S
		_path = walk.path(here, _sight_point())
	while _path.size() > 1 and here.distance_to(_path[0]) < 1.0:
		_path.remove_at(0)
	var next := Vector3(_path[0].x, global_position.y, _path[0].y)
	face(next)
	_move((next - global_position).normalized() * Vector3(1, 0, 1), delta)


## The walk point nearest the player from which they can be seen, so an officer goes round to the
## way in rather than to the nearest point behind a wall; the player's own spot when none in
## SIGHT_RANGE sees them.
## shortcut: scans every walk point (every REPATH_S); file them by cell if walk graphs grow large.
func _sight_point() -> Vector2:
	var goal := Vector2(_player.global_position.x, _player.global_position.z)
	var near: Array[Vector2] = []
	for p: Vector2 in walk.points:
		if p.distance_to(goal) <= SIGHT_RANGE:
			near.append(p)
	near.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(goal) < b.distance_squared_to(goal))
	for p in near.slice(0, SIGHT_TRIES):
		if clear_line(get_world_3d(), Vector3(p.x, global_position.y, p.y) + EYE, _player.chest()):
			return p
	return goal


## Gun out and aimed at the player's chest, or put away.
func _draw(on: bool) -> void:
	_body.aim_pose = on
	_gun.visible = on
	if on:
		var to := _player.chest() - (global_position + EYE)
		_body.aim_pitch = atan2(to.y, Vector2(to.x, to.z).length())


func _shoot() -> void:
	_shot_s = SHOT_EVERY
	shots_fired += 1
	_body.shot()
	Combat.fire_at(self, &"pistol", global_position + _body.global_basis * Player.MUZZLE_OFFSET, _player, SHOT_DAMAGE, HIT_CHANCE, _rng)


func _return(delta: float) -> void:
	if car == null or not is_instance_valid(car):
		_move(Vector3.ZERO, delta)
		return
	var to := (car.global_position - global_position) * Vector3(1, 0, 1)
	if to.length() <= BOARD_REACH:
		_ride()
		return
	face(car.global_position)
	_move(to.normalized(), delta)


func _move(wish: Vector3, delta: float) -> void:
	velocity = FootMotor.step(velocity, wish, FootMotor.Gait.RUN, is_on_floor(), false, delta)
	StepUp.apply(self, delta, Player.RADIUS, Player.STEP_HEIGHT)
	move_and_slide()
	_body.set_speed(Vector2(velocity.x, velocity.z).length())
