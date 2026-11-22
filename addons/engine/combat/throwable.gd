class_name Throwable
extends RigidBody3D
## A thrown bottle or grenade in flight. A Molotov bursts into fire where it first lands;
## a grenade bounces and explodes when its fuse runs out. Either hurts whoever is near.

## Called once with the burst's position, for the noise and the crime it makes.
signal burst(at: Vector3)

const RADIUS := 0.08
const FIRE_SIZE := Vector3(3.2, 1.2, 3.2)
const FIRE_TICK_S := 0.5
const FLASH_S := 0.35
## The flame and smoke an explosion leaves for a moment, so it is not just a glow.
const BLAST_FIRE := Vector3(2.5, 1.5, 2.5)
const BLAST_FIRE_S := 1.2
## Up close an explosion floors people; past this share of its radius it only hurts.
const KNOCK_SHARE := 0.6
## The least share of the damage at the edge of the radius.
const EDGE_SHARE := 0.25

var spec: Dictionary
var thrower: Node3D

var _burst := false
var _fuse_s := 0.0


## `spec` is the weapon's (a thrown kind); `thrower` is excluded from the bottle's
## path and is who the damage is from.
static func make(weapon: Dictionary, by: Node3D) -> Throwable:
	var t := Throwable.new()
	t.name = "Thrown_%s" % weapon.id
	t.spec = weapon
	t.thrower = by
	return t


func _ready() -> void:
	collision_layer = 0
	collision_mask = Layers.WORLD | Layers.VEHICLES | Layers.BODIES
	contact_monitor = true
	max_contacts_reported = 1
	continuous_cd = true
	mass = 0.6
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = RADIUS
	shape.shape = sphere
	add_child(shape)
	var mesh := WeaponMeshes.held(spec.id)
	add_child(mesh)
	if thrower is PhysicsBody3D:
		add_collision_exception_with(thrower)
	angular_velocity = Vector3(randf_range(-8, 8), randf_range(-3, 3), randf_range(-8, 8))
	_fuse_s = spec.get("fuse", 0.0)
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	if _burst or not spec.has("fuse"):
		return
	_fuse_s -= delta
	if _fuse_s <= 0.0:
		_explode()


func _on_body_entered(_body: Node) -> void:
	if spec.has("burn_s") and not _burst:
		_ignite.call_deferred()


## People (and for an explosion, cars) within `radius` of `at` with nothing solid between.
func _in_reach(at: Vector3, radius: float, mask: int) -> Array[Node3D]:
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sphere
	q.transform = Transform3D(Basis.IDENTITY, at)
	q.collision_mask = mask
	var space := get_world_3d().direct_space_state
	var out: Array[Node3D] = []
	for hit in space.intersect_shape(q, 32):
		var body := hit.collider as Node3D
		if body == null or not body.has_method("take_damage") or body in out:
			continue
		var los := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, body.global_position + Vector3.UP * Combat.CHEST_HEIGHT, Layers.WORLD)
		if space.intersect_ray(los).is_empty():
			out.append(body)
	return out


func _explode() -> void:
	_burst = true
	var at := global_position
	for body in _in_reach(at, spec.radius, Layers.BODIES | Layers.VEHICLES):
		var share: float = 1.0 - body.global_position.distance_to(at) / spec.radius
		var amount: float = spec.damage * maxf(share, EDGE_SHARE)
		if body is Car:
			# A car takes an explosion whole, not as a bullet's share.
			(body as Car).damage.hit(amount)
			continue
		body.take_damage(amount, thrower)
		if share > 1.0 - KNOCK_SHARE and body.has_method("knock_down") and not (body.has_method("is_dead") and body.is_dead()):
			body.knock_down()
	_flash(at)
	Sfx.at(&"explosion", at)
	burst.emit(at)
	queue_free()


func _ignite() -> void:
	_burst = true
	var at := global_position
	var ground := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at + Vector3.DOWN * 3.0, Layers.WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(ground)
	if not hit.is_empty():
		at = hit.position
	var patch := BurningPatch.new()
	patch.setup(spec, thrower)
	get_parent().add_child(patch)
	patch.global_position = at
	Sfx.at(&"glass_break", at)
	burst.emit(at)
	queue_free()


## A white-hot ball that swells and fades, with a light that throws the street into relief.
func _flash(at: Vector3) -> void:
	var ball := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 12
	sphere.rings = 6
	var mat := WeaponMeshes.emissive(Color(1.0, 0.75, 0.35))
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sphere.material = mat
	ball.mesh = sphere
	var light := OmniLight3D.new()
	light.light_color = Fire.FLAME
	light.light_energy = 8.0
	light.omni_range = spec.radius * 3.0
	ball.add_child(light)
	get_parent().add_child(ball)
	ball.global_position = at + Vector3.UP * 0.5
	ball.scale = Vector3.ONE * 0.3
	var tween := ball.create_tween().set_parallel()
	tween.tween_property(ball, "scale", Vector3.ONE * spec.radius * 0.6, FLASH_S)
	tween.tween_property(mat, "albedo_color:a", 0.0, FLASH_S)
	tween.tween_property(light, "light_energy", 0.0, FLASH_S)
	tween.chain().tween_callback(ball.queue_free)
	var blast := Fire.make(BLAST_FIRE)
	get_parent().add_child(blast)
	blast.global_position = at
	blast.get_tree().create_timer(BLAST_FIRE_S, false, true).timeout.connect(blast.queue_free)


## The spilled petrol burning: hurts everyone standing in it every half second, then dies out.
class BurningPatch extends Node3D:
	var _spec: Dictionary
	var _thrower: Node3D
	var _left_s := 0.0
	var _tick_s := 0.0

	func setup(weapon: Dictionary, by: Node3D) -> void:
		name = "BurningPatch"
		_spec = weapon
		_thrower = by
		_left_s = weapon.burn_s

	func _ready() -> void:
		add_child(Fire.make(FIRE_SIZE))

	func _physics_process(delta: float) -> void:
		_left_s -= delta
		if _left_s <= 0.0:
			queue_free()
			return
		_tick_s -= delta
		if _tick_s > 0.0:
			return
		_tick_s = FIRE_TICK_S
		var sphere := SphereShape3D.new()
		sphere.radius = _spec.radius
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = sphere
		q.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP * 0.8)
		q.collision_mask = Layers.BODIES
		var hurt: Array[Node3D] = []
		for hit in get_world_3d().direct_space_state.intersect_shape(q, 16):
			var body := hit.collider as Node3D
			if body and body.has_method("take_damage") and not body in hurt:
				hurt.append(body)
				body.take_damage(_spec.damage * FIRE_TICK_S, _thrower)

	func is_burning() -> bool:
		return _left_s > 0.0
