class_name Pedestrian
extends CharacterBody3D

signal died
## A townsperson walking the WalkGraph. Waits for people and cars in the way,
## turns back if they stay, falls over when a car hits them, and can be made to flee.

const WALK_SPEED := 1.4
const ARRIVE_RADIUS := 0.6
const PROBE_DISTANCE := 1.2
## How squarely (cosine) the walk must head into someone or a car for it to wait for them.
const HEAD_ON := 0.3
## A car moving faster than this knocks a pedestrian over.
const KNOCK_SPEED := 4.0
const DOWN_TIME := 3.0
const HIT_RADIUS := 0.55
const TURN_RATE := 8.0
## Share of townspeople who hit back instead of running.
const TOUGH_CHANCE := 0.3
const FIGHT_TIME := 15.0
const FIGHT_GIVE_UP_DISTANCE := 20.0
const PUNCH_REACH := 1.0
const PUNCH_DAMAGE := 8.0
const PUNCH_EVERY := 0.9
const CORPSE_TIME := 30.0
## How an armed man fights comes from his gun's `enemy` spec in WeaponSpecs: how far off
## he keeps, his range, how often he fires, how many rounds a burst and how surely they hit.
## These are hoods, not marksmen: less often and less surely than the police.
## Seconds between the rounds of a burst.
const BURST_GAP := 0.09
## How often the walk checks for someone in its way: often enough to stop in time at a stroll.
const BLOCK_CHECK_S := 0.1
## Closer than this, people turn their head to watch `onlooked`.
const LOOK_RANGE := 7.0

var brain: PedBrain
var health := Health.new()
var tough := false
## Told when the player hurts or kills this person; null means nobody is told.
var crime_log: CrimeLog
## Someone passers-by glance at when near (the player); null for nobody.
var onlooked: Node3D
## Stands where placed instead of walking the graph (story characters waiting for the player).
var hold := false
## Walks these points in a loop instead of the graph (a watchman's beat); empty for none.
var beat: PackedVector3Array = []
var _beat_index := 0

var _foe: Node3D
var _gun: Node3D
var _weapon: Dictionary = {}
var _shot_s := 0.0
var _burst_left := 0
var _rng := RandomNumberGenerator.new()
var _fight_s := 0.0
var _punch_s := 0.0
var _dead := false

var _body: BodyMesh
var _down_s := 0.0
var _block_check_s := 0.0
var _was_blocked := false
var _hit_probe: PhysicsShapeQueryParameters3D
## Gliding along the walk graph without physics (see go_light).
var _light := false
var _capsule: CapsuleShape3D


static func spawn(graph: WalkGraph, node: int, seed: int) -> Pedestrian:
	var p := Pedestrian.new()
	p.brain = PedBrain.new(graph, node, seed)
	p.tough = tough_for(seed)
	p._body = BodyMesh.build(seed)
	p._body.set_idle(BodyMesh.idle_for(seed))
	p.add_child(p._body)
	var at := graph.points[node]
	p.position = Vector3(at.x, graph.height_at(at) + GroundBuilder.KERB_HEIGHT + 0.05, at.y)
	# Spread over frames, so a crowd does not probe all at once.
	p._block_check_s = posmod(seed, 6) / 60.0
	return p


## Poses the body at most every `seconds` (BodyMesh.pose_every_s): fewer for people far off.
func pose_every(seconds: float) -> void:
	_body.pose_every_s = seconds


## Far from the player: glides along its walk edge at walking pace, at the walk graph's height,
## without move_and_slide, collision checks or waiting for others. Back to full by go_full, or by
## itself once hurt, scared, fighting or knocked down.
func go_light() -> void:
	_light = true


func go_full() -> void:
	_light = false
	_body.visible = true


## Draws the body or not; the person walks on either way. Population hides gliders out of view.
func show_body(shown: bool) -> void:
	_body.visible = shown


func is_light() -> bool:
	return _light


## Whether another person's or a car's body overlaps this one: a light walker passes through
## others, and switched back there the physics would fling them apart.
func overlaps_someone() -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _capsule
	q.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP * Player.HEIGHT / 2.0)
	q.collision_mask = Layers.BODIES | Layers.VEHICLES
	q.exclude = [get_rid()]
	return not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _init() -> void:
	name = "Pedestrian"
	_stand_up()
	floor_snap_length = 0.3
	# With no fall pressing them down (see _physics_process), blocking on a wall stopped a walker
	# dead against a bumper it should slide along.
	floor_block_on_wall = false
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.height = Player.HEIGHT
	capsule.radius = Player.RADIUS
	_capsule = capsule
	shape.shape = capsule
	shape.position.y = Player.HEIGHT / 2.0
	add_child(shape)
	_hit_probe = PhysicsShapeQueryParameters3D.new()
	var probe := CapsuleShape3D.new()
	probe.height = Player.HEIGHT
	probe.radius = HIT_RADIUS
	_hit_probe.shape = probe
	_hit_probe.collision_mask = Layers.VEHICLES


## Whether the person spawned with `seed` hits back when attacked.
static func tough_for(seed: int) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["tough", seed])
	return rng.randf() < TOUGH_CHANCE


func take_damage(amount: float, from: Node3D) -> void:
	if _dead:
		return
	go_full()
	health.damage(amount)
	if crime_log and from is Player:
		crime_log.report(Wanted.Crime.MURDER if health.is_dead() else Wanted.Crime.ASSAULT, global_position)
	if health.is_dead():
		_die()
		return
	_body.flinch(from.global_position if from else global_position - _body.global_basis.z)
	if tough and from and from.has_method("take_damage"):
		_foe = from
		_fight_s = 0.0
	else:
		flee_from(from.global_position if from else global_position)


func hear_gunshot(at: Vector3) -> void:
	if not _dead and not tough and not is_fighting():
		flee_from(at)


## Gives this person a gun (&"pistol", &"shotgun" or &"vosa"): in a fight they hang back
## and shoot instead of punching.
func arm(weapon: StringName = &"pistol") -> void:
	var spec := WeaponSpecs.get_spec(weapon)
	if not spec.has("enemy"):
		push_error("Pedestrian.arm: '%s' is not a gun anyone can be given" % weapon)
		return
	_weapon = spec
	_body.held = weapon
	_gun = WeaponMeshes.held(weapon)
	# The player's grip, so the barrel follows the hand's -Y.
	_gun.position = Vector3(0, -0.07, 0)
	_gun.rotation.x = -PI / 2.0
	_gun.visible = false
	_body.right_hand().add_child(_gun)
	# Seeded from who he is, not where he landed in memory, so a fight plays the same each run.
	_rng.seed = hash([String(name), weapon])


func is_armed() -> bool:
	return _gun != null


## The gun in hand, or &"" for none.
func weapon() -> StringName:
	return _weapon.get("id", &"")


## Turns to `yaw` radians (0 faces -Z); the body turns, not the capsule.
func face(yaw: float) -> void:
	_body.rotation.y = yaw


## Goes for `foe` with fists, as if `foe` had hit first.
func attack(foe: Node3D) -> void:
	_foe = foe
	_fight_s = 0.0


func is_fighting() -> bool:
	return _foe != null


func is_dead() -> bool:
	return _dead


func _die() -> void:
	_dead = true
	_foe = null
	collision_layer = 0
	collision_mask = Layers.WORLD
	_body.fall()
	velocity = Vector3.ZERO
	died.emit()
	get_tree().create_timer(CORPSE_TIME, false, true).timeout.connect(queue_free)


func is_down() -> bool:
	return _down_s > 0.0


func flee_from(pos: Vector3) -> void:
	brain.flee_from(Vector2(pos.x, pos.z))


func knock_down() -> void:
	_down_s = DOWN_TIME
	# Lying down, out of everyone's way, so the car that hit them drives on.
	collision_layer = 0
	collision_mask = Layers.WORLD
	_body.fall()
	brain.clear()


func _stand_up() -> void:
	collision_layer = Layers.BODIES
	collision_mask = Layers.WORLD | Layers.BODIES | Layers.VEHICLES
	if _body:
		_body.rise()


func _physics_process(delta: float) -> void:
	if _dead:
		return
	brain.tick(delta)
	if _light:
		if is_down() or is_fighting() or brain.is_fleeing():
			go_full()
		else:
			_glide(delta)
			return
	if is_down():
		_down_s -= delta
		if _down_s <= BodyMesh.GET_UP_S:
			_body.get_up()
		if _down_s <= 0.0:
			_down_s = 0.0
			_stand_up()
		velocity = FootMotor.step(velocity, Vector3.ZERO, FootMotor.Gait.WALK, is_on_floor(), false, delta)
		move_and_slide()
		return
	if _hit_by_car():
		knock_down()
		return
	_body.aim_pose = is_fighting()
	if _gun and not is_fighting():
		_gun.visible = false
	_body.panic = brain.is_fleeing()
	_body.looking = _watch_onlooked()
	if is_fighting():
		_fight(delta)
		return
	var wish := _wish_dir()
	var gait := FootMotor.Gait.RUN if brain.is_fleeing() else FootMotor.Gait.WALK
	# Someone fleeing shoulders past and slides along obstacles instead of waiting.
	_block_check_s -= delta
	if _block_check_s <= 0.0:
		_block_check_s = BLOCK_CHECK_S
		_was_blocked = wish != Vector3.ZERO and not brain.is_fleeing() and _blocked(wish)
	if wish != Vector3.ZERO and not brain.is_fleeing() and _was_blocked:
		brain.blocked(delta)
		wish = Vector3.ZERO
	else:
		brain.clear()
	# FootMotor's slowest gait is a brisk walk; townspeople stroll.
	var scale := 1.0 if brain.is_fleeing() else WALK_SPEED / FootMotor.WALK_SPEED
	velocity = FootMotor.step(velocity, wish * scale, gait, is_on_floor(), false, delta)
	# Pressing into the floor every tick makes move_and_slide collide and slide on it, about
	# three times the cost of a level move; floor snap still holds them down kerbs and slopes.
	if is_on_floor():
		velocity.y = 0.0
	# Its probes cost more than the walk itself; a step first shows up as a wall touched.
	if is_on_wall():
		StepUp.apply(self, delta, Player.RADIUS, Player.STEP_HEIGHT)
	move_and_slide()
	var flat := Vector3(velocity.x, 0, velocity.z)
	_body.set_speed(flat.length())
	if flat.length() > 0.2:
		_body.rotation.y = lerp_angle(_body.rotation.y, atan2(-flat.x, -flat.z), 1.0 - exp(-TURN_RATE * delta))


## The light walk: straight along the edge at strolling pace, standing on the walk graph.
func _glide(delta: float) -> void:
	var wish := _wish_dir()
	velocity = wish * WALK_SPEED
	var at := global_position + velocity * delta
	at.y = brain.graph.height_at(Vector2(at.x, at.z)) + GroundBuilder.KERB_HEIGHT
	global_position = at
	_body.set_speed(WALK_SPEED if wish != Vector3.ZERO else 0.0)
	if wish != Vector3.ZERO:
		_body.rotation.y = atan2(-wish.x, -wish.z)


## Closes in on the foe and punches; gives up after FIGHT_TIME, at a distance,
## or when the foe is gone, dead or in a car.
func _fight(delta: float) -> void:
	_fight_s += delta
	_punch_s = maxf(_punch_s - delta, 0.0)
	var foe_ok := is_instance_valid(_foe) and _foe.is_inside_tree()
	if foe_ok and _foe.has_method("is_driving") and _foe.is_driving():
		foe_ok = false
	if foe_ok and "health" in _foe and _foe.health.is_dead():
		foe_ok = false
	var to := (_foe.global_position - global_position) * Vector3(1, 0, 1) if foe_ok else Vector3.ZERO
	# A gun reaches further than fists, so an armed man follows further before giving up.
	var give_up: float = _weapon.enemy.range * 2.0 if is_armed() else FIGHT_GIVE_UP_DISTANCE
	if not foe_ok or _fight_s > FIGHT_TIME or to.length() > give_up:
		_foe = null
		return
	if is_armed():
		_gunfight(to, delta)
		return
	var wish := to.normalized() if to.length() > PUNCH_REACH else Vector3.ZERO
	velocity = FootMotor.step(velocity, wish, FootMotor.Gait.RUN, is_on_floor(), false, delta)
	StepUp.apply(self, delta, Player.RADIUS, Player.STEP_HEIGHT)
	move_and_slide()
	_body.set_speed(Vector2(velocity.x, velocity.z).length())
	_body.rotation.y = atan2(-to.x, -to.z)
	if to.length() <= PUNCH_REACH + 0.3 and _punch_s <= 0.0:
		_punch_s = PUNCH_EVERY
		_body.strike(&"fists")
		_foe.take_damage(PUNCH_DAMAGE, self)
		Sfx.at(&"hit_punch", _foe.global_position + Vector3.UP * Combat.CHEST_HEIGHT)


## Closes to the gun's keeping distance, then stands and fires (in bursts, for an
## automatic) whenever the foe is in sight and range.
func _gunfight(to: Vector3, delta: float) -> void:
	var use: Dictionary = _weapon.enemy
	_shot_s = maxf(_shot_s - delta, 0.0)
	var eye := global_position + Vector3.UP * 1.5
	var chest: Vector3 = _foe.chest() if _foe.has_method("chest") else _foe.global_position + Vector3.UP * Combat.CHEST_HEIGHT
	var can_shoot: bool = to.length() <= use.range and Officer.clear_line(get_world_3d(), eye, chest)
	var wish := to.normalized() if to.length() > use.keep or not can_shoot else Vector3.ZERO
	velocity = FootMotor.step(velocity, wish, FootMotor.Gait.RUN, is_on_floor(), false, delta)
	StepUp.apply(self, delta, Player.RADIUS, Player.STEP_HEIGHT)
	move_and_slide()
	_body.set_speed(Vector2(velocity.x, velocity.z).length())
	_body.rotation.y = atan2(-to.x, -to.z)
	_body.aim_pose = can_shoot
	_gun.visible = can_shoot
	if not can_shoot:
		return
	_body.aim_pitch = atan2((chest - eye).y, to.length())
	if _shot_s <= 0.0:
		if _burst_left <= 0:
			_burst_left = use.burst
		_burst_left -= 1
		_shot_s = BURST_GAP if _burst_left > 0 else use.every
		_body.shot()
		var muzzle := global_position + _body.global_basis * Player.MUZZLE_OFFSET
		var damage: float = use.damage * WeaponSpecs.falloff(_weapon, muzzle.distance_to(chest))
		Combat.fire_at(self, _weapon.id, muzzle, _foe, damage, use.hit_chance, _rng)


## Points the head at `onlooked` while they are near; false when nobody is.
func _watch_onlooked() -> bool:
	if not is_instance_valid(onlooked) or brain.is_fleeing():
		return false
	if global_position.distance_to(onlooked.global_position) > LOOK_RANGE:
		return false
	_body.look_at_point = onlooked.global_position + Vector3.UP * BodyMesh.EYE_HEIGHT
	return true


func _wish_dir() -> Vector3:
	if not beat.is_empty():
		return _beat_dir()
	if hold or brain.is_loitering():
		return Vector3.ZERO
	var target := brain.graph.points[brain.target]
	var here := Vector2(global_position.x, global_position.z)
	if here.distance_to(target) < ARRIVE_RADIUS:
		brain.arrive()
		target = brain.graph.points[brain.target]
	var to := target - here
	if to.length() < 0.01:
		return Vector3.ZERO
	var d := to.normalized()
	return Vector3(d.x, 0, d.y)


## Someone or some car stands in the way within PROBE_DISTANCE (world clutter is walked around).
## Only what the walk heads into counts: brushing a bumper sideways is no reason to wait, and
## waiting there deadlocks with a car that waits for the walker in front of it.
func _blocked(wish: Vector3) -> bool:
	var hit := KinematicCollision3D.new()
	if not test_move(global_transform, wish * PROBE_DISTANCE, hit):
		return false
	var other := hit.get_collider()
	return (other is CharacterBody3D or other is Car) and hit.get_normal().dot(-wish) > HEAD_ON


func _hit_by_car() -> bool:
	_hit_probe.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP * Player.HEIGHT / 2.0)
	for hit in get_world_3d().direct_space_state.intersect_shape(_hit_probe, 4):
		var car := hit.collider as Car
		if car and car.linear_velocity.length() > KNOCK_SPEED:
			return true
	return false


func _beat_dir() -> Vector3:
	var to := (beat[_beat_index] - global_position) * Vector3(1, 0, 1)
	if to.length() < ARRIVE_RADIUS:
		_beat_index = (_beat_index + 1) % beat.size()
		to = (beat[_beat_index] - global_position) * Vector3(1, 0, 1)
	return to.normalized() if to.length() > 0.01 else Vector3.ZERO


## Whether this person, looking where their body faces, can see `target`: near enough,
## within a cone ahead, and nothing solid between.
func can_see(target: Node3D, reach: float, half_angle: float) -> bool:
	var to := target.global_position - global_position
	if to.length() > reach:
		return false
	var ahead := -_body.global_basis.z
	if absf(Vector2(ahead.x, ahead.z).angle_to(Vector2(to.x, to.z))) > half_angle:
		return false
	return Officer.clear_line(get_world_3d(), global_position + Vector3.UP * 1.6, target.global_position + Vector3.UP * 1.4)
