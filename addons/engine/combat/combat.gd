class_name Combat
extends RefCounted
## Turns a swing or a shot into what it hits. Anything with
## take_damage(amount: float, from: Node3D) can be hurt.

const CHEST_HEIGHT := 1.1
const MIN_SWING_RADIUS := 0.6
const SHOT_MASK := Layers.WORLD | Layers.BODIES | Layers.VEHICLES


## People within a swing of `reach` metres in front of `origin` (feet position).
## Cars shrug off fists and bats, so they are never returned.
static func melee_hits(world: World3D, origin: Vector3, forward: Vector3, reach: float, exclude: Array[RID]) -> Array[Node3D]:
	var sphere := SphereShape3D.new()
	sphere.radius = maxf(MIN_SWING_RADIUS, reach / 2.0)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sphere
	var flat := Vector3(forward.x, 0, forward.z).normalized()
	q.transform = Transform3D(Basis.IDENTITY, origin + flat * reach / 2.0 + Vector3.UP * CHEST_HEIGHT)
	q.collision_mask = Layers.BODIES
	q.exclude = exclude
	var out: Array[Node3D] = []
	var eye := origin + Vector3.UP * CHEST_HEIGHT
	for hit in world.direct_space_state.intersect_shape(q, 8):
		var body := hit.collider as Node3D
		if body == null or not body.has_method("take_damage") or body in out:
			continue
		# No punching through walls: the target's chest must be in plain sight.
		var los := PhysicsRayQueryParameters3D.create(eye, body.global_position + Vector3.UP * CHEST_HEIGHT, Layers.WORLD)
		if world.direct_space_state.intersect_ray(los).is_empty():
			out.append(body)
	return out


## The first thing between `from` and `to`: {hit: damageable Node3D or null, point, normal}.
static func shoot(world: World3D, from: Vector3, to: Vector3, exclude: Array[RID]) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, SHOT_MASK, exclude)
	var r := world.direct_space_state.intersect_ray(q)
	if r.is_empty():
		return {hit = null, point = to, normal = Vector3.ZERO}
	var body := r.collider as Node3D
	return {hit = body if body and body.has_method("take_damage") else null, point = r.position, normal = r.normal}


## A shot from `gun` (a WeaponSpecs id) fired by someone the game controls at `target`'s
## chest from `muzzle`: hits with `hit_chance` (less with distance), and always shows the
## flash and a tracer and sounds the report, so misses still read as shots. Returns whether it hit.
static func fire_at(shooter: Node3D, gun: StringName, muzzle: Vector3, target: Node3D, damage: float, hit_chance: float, rng: RandomNumberGenerator) -> bool:
	var aim: Vector3 = target.chest() if target.has_method("chest") else target.global_position + Vector3.UP * CHEST_HEIGHT
	var hit := rng.randf() < hit_chance - muzzle.distance_to(aim) / 100.0
	var parent := shooter.get_parent()
	if hit:
		target.take_damage(damage, shooter)
		ImpactFx.hit(parent, aim, (muzzle - aim).normalized(), target)
	else:
		aim += Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.5, 0.8), rng.randf_range(-1, 1))
	ImpactFx.muzzle(parent, muzzle, aim - muzzle)
	Sfx.at(StringName("shot_%s" % WeaponSpecs.sound_id(gun)), muzzle)
	WeaponMeshes.tracer(parent, muzzle, aim, Arsenal.TRACER_S)
	return hit
