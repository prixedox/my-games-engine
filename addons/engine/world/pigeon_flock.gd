class_name PigeonFlock
extends Node3D
## A handful of pigeons drawn as one MultiMesh: they wander and peck round their spot,
## burst up and away when someone comes close, circle overhead, then land again.

enum State { GROUNDED, FLEEING, CIRCLING, LANDING }

const SCARE_RADIUS := 6.0
## They only come down again once nobody is this close.
const CALM_RADIUS := 12.0
const WANDER_RADIUS := 3.5
const WALK_SPEED := 0.45
const FLIGHT_SPEED := 7.0
const FLEE_TIME := 1.6
const CIRCLE_TIME := Vector2(7.0, 12.0)
const CIRCLE_RADIUS := 9.0
const CIRCLE_HEIGHT := 13.0
const LAND_SPEED := 5.0
const SCALE := 1.0

var state := State.GROUNDED
## Per bird: position relative to the flock's home, velocity, facing.
var positions: Array[Vector3] = []
var velocities: Array[Vector3] = []
var yaws: PackedFloat32Array = []
var _targets: Array[Vector3] = []
var _timer := 0.0
var _angle := 0.0
var _rng := RandomNumberGenerator.new()
var _mm: MultiMesh


## A flock of `count` pigeons on the ground round this node's origin, laid out from `seed`.
func setup(count: int, seed: int) -> void:
	_rng.seed = seed
	for i in count:
		var at := _ground_spot()
		positions.append(at)
		velocities.append(Vector3.ZERO)
		yaws.append(_rng.randf() * TAU)
		_targets.append(at)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_custom_data = true
	_mm.mesh = PigeonMesh.mesh()
	_mm.instance_count = count
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Birds"
	mmi.multimesh = _mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The flock flies far from its origin, so cull by a box covering its whole circuit.
	mmi.custom_aabb = AABB(Vector3(-CIRCLE_RADIUS * 3.0, -1.0, -CIRCLE_RADIUS * 3.0), Vector3(CIRCLE_RADIUS * 6.0, CIRCLE_HEIGHT * 2.0, CIRCLE_RADIUS * 6.0))
	add_child(mmi)
	_write()


func _physics_process(delta: float) -> void:
	step(delta, _threats())
	_write()


## Advances the flock by `delta` seconds; `threats` are positions relative to home of
## anyone who might scare the birds.
func step(delta: float, threats: Array[Vector3]) -> void:
	_timer -= delta
	match state:
		State.GROUNDED:
			if _nearest(threats) < SCARE_RADIUS:
				_flee(threats)
			else:
				_wander(delta)
		State.FLEEING:
			for i in positions.size():
				velocities[i].y = move_toward(velocities[i].y, 1.5, delta * 4.0)
				positions[i] += velocities[i] * delta
			if _timer <= 0.0:
				state = State.CIRCLING
				_timer = _rng.randf_range(CIRCLE_TIME.x, CIRCLE_TIME.y)
		State.CIRCLING:
			_angle += delta * FLIGHT_SPEED / CIRCLE_RADIUS
			for i in positions.size():
				var a := _angle + TAU * i / positions.size()
				var target := Vector3(cos(a) * CIRCLE_RADIUS, CIRCLE_HEIGHT + sin(a * 2.0 + i) * 1.5, sin(a) * CIRCLE_RADIUS)
				_fly_to(i, target, FLIGHT_SPEED, delta)
			if _timer <= 0.0 and _nearest(threats) > CALM_RADIUS:
				state = State.LANDING
				for i in positions.size():
					_targets[i] = _ground_spot()
		State.LANDING:
			var landed := true
			for i in positions.size():
				_fly_to(i, _targets[i], LAND_SPEED, delta)
				landed = landed and positions[i].distance_to(_targets[i]) < 0.05
			if _nearest(threats) < SCARE_RADIUS:
				_flee(threats)
			elif landed:
				state = State.GROUNDED
				for i in positions.size():
					velocities[i] = Vector3.ZERO
					positions[i] = _targets[i]


func is_airborne() -> bool:
	return state != State.GROUNDED


func _ground_spot() -> Vector3:
	var at := Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * WANDER_RADIUS
	return Vector3(at.x, 0.0, at.y)


## Strolls each bird towards its own spot, picking a new one on arrival, now and then.
func _wander(delta: float) -> void:
	for i in positions.size():
		var to := _targets[i] - positions[i]
		if to.length() < 0.05:
			if _rng.randf() < delta * 0.5:
				_targets[i] = _ground_spot()
			continue
		positions[i] += to.normalized() * minf(WALK_SPEED * delta, to.length())
		yaws[i] = atan2(to.x, to.z)


## Every bird bursts up and away from the nearest threat, each at its own angle.
func _flee(threats: Array[Vector3]) -> void:
	var from := _nearest_point(threats)
	state = State.FLEEING
	_timer = FLEE_TIME
	for i in positions.size():
		var away := positions[i] - from
		away.y = 0.0
		if away.length() < 0.01:
			away = Vector3.RIGHT
		var dir := away.normalized().rotated(Vector3.UP, _rng.randf_range(-0.7, 0.7))
		velocities[i] = dir * FLIGHT_SPEED + Vector3.UP * _rng.randf_range(3.0, 5.0)


func _fly_to(i: int, target: Vector3, speed: float, delta: float) -> void:
	var to := target - positions[i]
	var v := to.normalized() * minf(speed, to.length() / maxf(delta, 0.001))
	velocities[i] = velocities[i].lerp(v, minf(1.0, delta * 3.0))
	positions[i] += velocities[i] * delta
	if Vector2(velocities[i].x, velocities[i].z).length() > 0.1:
		yaws[i] = atan2(velocities[i].x, velocities[i].z)


func _nearest(threats: Array[Vector3]) -> float:
	var best := INF
	for t in threats:
		best = minf(best, Vector2(t.x, t.z).distance_to(Vector2.ZERO))
	return best


func _nearest_point(threats: Array[Vector3]) -> Vector3:
	var best := Vector3.ZERO
	var d := INF
	for t in threats:
		var dt := Vector2(t.x, t.z).length()
		if dt < d:
			d = dt
			best = t
	return best


## People, the player and cars near the flock, relative to its home.
func _threats() -> Array[Vector3]:
	var query := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = SCARE_RADIUS if state == State.GROUNDED or state == State.LANDING else CALM_RADIUS
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, global_position)
	query.collision_mask = Layers.BODIES | Layers.VEHICLES
	var out: Array[Vector3] = []
	for hit: Dictionary in get_world_3d().direct_space_state.intersect_shape(query, 8):
		out.append((hit.collider as Node3D).global_position - global_position)
	return out


func _write() -> void:
	var flap := 1.0 if is_airborne() else 0.0
	for i in positions.size():
		_mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaws[i]).scaled(Vector3.ONE * SCALE), positions[i]))
		_mm.set_instance_custom_data(i, Color(flap, float(i) * 0.37, 0, 0))
