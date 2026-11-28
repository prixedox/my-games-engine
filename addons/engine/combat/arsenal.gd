class_name Arsenal
extends Node
## The player's weapons: what they own, what is in hand, and pulling the trigger.

signal fired(id: StringName, hit: Dictionary)
## Something loud happened at `at`; people within `radius` hear it.
signal noise(at: Vector3, radius: float)
signal changed

const GUNSHOT_RADIUS := 25.0
const TRACER_S := 0.06
## How far ahead a throw aims, and the extra upward speed that makes it an arc.
const THROW_AIM_M := 25.0
const THROW_LIFT := 3.5
const HIT_SOUNDS := {&"bat": &"hit_bat", &"knife": &"impact_flesh"}

var current: StringName = &"fists"
var states: Dictionary = {}
var aiming := false

var _player: Player
var _camera: FollowCamera
var _crime_log: CrimeLog
var _enabled := true
var _held: Node3D
## The weapon as drawn in first person, under the camera.
var _view := ViewModel.new()
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	name = "Arsenal"
	states[&"fists"] = WeaponState.new(WeaponSpecs.get_spec(&"fists"))


## `crime_log` hears about every shot fired; without it nobody minds.
func setup(player: Player, camera: FollowCamera, crime_log: CrimeLog = null) -> void:
	_player = player
	_camera = camera
	camera.camera.add_child(_view)
	_view.dress(Player.BODY_SEED)
	_crime_log = crime_log


func owned() -> Array[StringName]:
	var out: Array[StringName] = []
	for id in WeaponSpecs.order():
		if states.has(id):
			out.append(id)
	return out


func give(id: StringName, ammo := 0) -> void:
	if not states.has(id):
		states[id] = WeaponState.new(WeaponSpecs.get_spec(id))
	if ammo > 0:
		states[id].add_ammo(ammo)
	changed.emit()


func select(id: StringName) -> void:
	if not states.has(id) or id == current:
		return
	if states[current].is_reloading():
		Sfx.stop(StringName("reload_%s" % WeaponSpecs.sound_id(current)))
	states[current].cancel_reload()
	current = id
	_show_held()
	changed.emit()


## The first owned weapon of group `g`, or the next owned one after the weapon in hand
## when that is already from `g`.
func select_group(g: int) -> void:
	var mine: Array[StringName] = []
	for id: StringName in WeaponSpecs.groups()[g]:
		if states.has(id):
			mine.append(id)
	if mine.is_empty():
		return
	var at := mine.find(current)
	select(mine[(at + 1) % mine.size()] if at != -1 else mine[0])


## Next (+1) or previous (-1) owned weapon, wrapping.
func cycle(step: int) -> void:
	var list := owned()
	select(list[posmod(list.find(current) + step, list.size())])


func strip_to_fists() -> void:
	for id in states.keys():
		if id != &"fists":
			states.erase(id)
	current = &"fists"
	_show_held()
	changed.emit()


func set_enabled(on: bool) -> void:
	_enabled = on
	if not on:
		_set_aim(false)


func _can_act() -> bool:
	return _enabled and not _player.is_driving() and not _player.is_tumbling() and not _player.health.is_dead()


func _unhandled_input(event: InputEvent) -> void:
	if not _can_act():
		return
	for g in WeaponSpecs.GROUPS.size():
		if event.is_action_pressed("slot_%d" % (g + 1)):
			select_group(g)
	if event.is_action_pressed("next_weapon"):
		cycle(1)
	elif event.is_action_pressed("prev_weapon"):
		cycle(-1)


func _physics_process(delta: float) -> void:
	for state: WeaponState in states.values():
		state.tick(delta)
	_show_view()
	if not _can_act():
		_set_aim(false)
		return
	_set_aim(Input.is_action_pressed("aim"))
	# In first person the body follows the view up and down, so a raise to aim starts already on target.
	if aiming or _player.first_person:
		_player.set_aim_pitch(_camera.pitch)
	var state: WeaponState = states[current]
	var was_reloading := state.is_reloading()
	if Input.is_action_just_pressed("reload"):
		state.start_reload()
	# Fists, bats and automatics go on while the button is held; other guns fire per pull.
	var pull := Input.is_action_pressed("fire") if state.is_automatic() or not state.uses_ammo() else Input.is_action_just_pressed("fire")
	if pull and state.fire():
		_attack()
		if state.is_thrown():
			# The next bottle comes out of the pocket on its own.
			state.start_reload()
			was_reloading = true
		changed.emit()
	if state.is_reloading() and not was_reloading and not state.is_thrown():
		_player.reload_motion(current)
		Sfx.at(StringName("reload_%s" % WeaponSpecs.sound_id(current)), _player.chest())
		changed.emit()


func _set_aim(on: bool) -> void:
	if on == aiming:
		return
	aiming = on
	_player.set_aiming(on)
	# In a car the camera belongs to the chase view; leave it alone.
	if not _player.is_driving():
		_camera.set_aim(on)


func _attack() -> void:
	var spec: Dictionary = states[current].spec
	var exclude: Array[RID] = [_player.get_rid()]
	if spec.kind == &"thrown":
		_throw(spec, exclude)
		return
	if spec.kind == &"melee":
		_player.strike(current)
		_view.swing()
		Sfx.at(StringName("swing_%s" % WeaponSpecs.sound_id(current)), _player.chest())
		var hits := Combat.melee_hits(_player.get_world_3d(), _player.global_position, _player.facing(), spec.reach, exclude)
		for target in hits:
			target.take_damage(spec.damage, _player)
		if not hits.is_empty():
			Sfx.at(HIT_SOUNDS.get(WeaponSpecs.sound_id(current), &"hit_punch"), hits[0].global_position + Vector3.UP * Combat.CHEST_HEIGHT)
		fired.emit(current, {hit = hits[0] if not hits.is_empty() else null})
		return
	_player.shot()
	_view.kick()
	var muzzle := _safe_muzzle(exclude)
	var aim_point := _crosshair_point(spec.range, exclude)
	var aim_dir := (aim_point - muzzle).normalized()
	var dir := _spread(aim_dir, spec, states[current].shot_climb)
	var result := _volley(spec, muzzle, aim_dir, dir, exclude)
	ImpactFx.muzzle(_player.get_parent(), muzzle, dir)
	Sfx.at(StringName("shot_%s" % WeaponSpecs.sound_id(current)), muzzle)
	fired.emit(current, result)
	noise.emit(muzzle, GUNSHOT_RADIUS)
	if _crime_log:
		_crime_log.report(Wanted.Crime.GUNFIRE, muzzle)
		if result.hit is Car and result.hit.has_meta("police"):
			_crime_log.report(Wanted.Crime.POLICE_CAR, result.point)


## Lobs the throwable towards the crosshair, a little above it so it carries in an arc.
func _throw(spec: Dictionary, exclude: Array[RID]) -> void:
	_player.strike(current)
	_view.swing()
	Sfx.at(&"swing_fists", _player.chest())
	var from := _player.chest() + _player.facing() * 0.5 + Vector3.UP * 0.4
	var dir := (_crosshair_point(THROW_AIM_M, exclude) - from).normalized()
	var t := Throwable.make(spec, _player)
	_player.get_parent().add_child(t)
	t.global_position = from
	t.linear_velocity = dir * spec.throw_speed + Vector3.UP * THROW_LIFT
	t.burst.connect(_on_burst)
	fired.emit(current, {hit = null, thrown = t})


func _on_burst(at: Vector3) -> void:
	noise.emit(at, GUNSHOT_RADIUS * 2.0)
	if _crime_log:
		_crime_log.report(Wanted.Crime.GUNFIRE, at)


## The gun's muzzle, or the chest when the muzzle pokes into a wall or a car:
## a ray starting inside a shape does not see that shape and would pass through it.
func _safe_muzzle(exclude: Array[RID]) -> Vector3:
	var chest := _player.chest()
	var muzzle := _player.muzzle()
	var r := Combat.shoot(_player.get_world_3d(), chest, muzzle, exclude)
	return chest if r.point.distance_to(muzzle) > 0.001 else muzzle


## Where the crosshair (screen centre) points, out to `reach`. The ray starts level
## with the player, so nothing between the camera and the player becomes the target.
func _crosshair_point(reach: float, exclude: Array[RID]) -> Vector3:
	var cam := _camera.camera
	var forward := -cam.global_basis.z
	var from := cam.global_position + forward * maxf((_player.chest() - cam.global_position).dot(forward), 0.0)
	var to := from + forward * reach
	var r := Combat.shoot(_player.get_world_3d(), from, to, exclude)
	return r.point


## Fires one round along `dir`, or for a shotgun `pellets` rounds in a cone round
## `aim_dir`. Each target takes the sum of what reached it, less with distance, and a
## shotgun blast at close range knocks people over. Returns the first round's result.
func _volley(spec: Dictionary, muzzle: Vector3, aim_dir: Vector3, dir: Vector3, exclude: Array[RID]) -> Dictionary:
	var parent := _player.get_parent()
	var pellets: int = spec.get("pellets", 1)
	var damage := {}
	var first := {}
	for i in pellets:
		var ray := dir if pellets == 1 else _cone(aim_dir, spec.spread_move if not _steady() else spec.spread_aim)
		var r := Combat.shoot(_player.get_world_3d(), muzzle, muzzle + ray * spec.range, exclude)
		if first.is_empty():
			first = r
		if r.hit:
			damage[r.hit] = damage.get(r.hit, 0.0) + spec.damage * WeaponSpecs.falloff(spec, muzzle.distance_to(r.point))
		if r.normal != Vector3.ZERO:
			ImpactFx.hit(parent, r.point, r.normal, r.hit)
		WeaponMeshes.tracer(parent, muzzle, r.point, TRACER_S)
	for target: Node3D in damage:
		target.take_damage(damage[target], _player)
		var close: bool = muzzle.distance_to(target.global_position + Vector3.UP * Combat.CHEST_HEIGHT) <= spec.get("knock_down", 0.0)
		if close and target.has_method("knock_down") and not target.is_dead():
			target.knock_down()
	if first.hit and damage.has(first.hit):
		first.damage = damage[first.hit]
	return first


func _steady() -> bool:
	return aiming and Vector2(_player.velocity.x, _player.velocity.z).length() < 0.5


## Aim spread, steadier when aiming still, plus whatever a burst has built up.
func _spread(dir: Vector3, spec: Dictionary, climb: float) -> Vector3:
	if spec.has("pellets"):
		return dir
	var degrees: float = (spec.spread_aim if _steady() else spec.spread_move) + climb
	return _cone(dir, degrees)


## A random direction within `degrees` of `dir`, evenly over the disc.
func _cone(dir: Vector3, degrees: float) -> Vector3:
	var axis := dir.cross(Vector3.UP).normalized() if absf(dir.y) < 0.99 else Vector3.RIGHT
	axis = axis.rotated(dir, _rng.randf() * TAU)
	return dir.rotated(axis, deg_to_rad(degrees) * sqrt(_rng.randf()))


## In first person the weapon is drawn by the view model; the one in the body's hand only casts the shadow.
func _show_view() -> void:
	var first := _camera.is_first_person() and not _player.is_driving()
	_view.visible = first
	if _view.weapon != current:
		_view.show_weapon(current)
	_view.aiming = aiming
	_view.speed = Vector2(_player.velocity.x, _player.velocity.z).length()
	if _held:
		var cast := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if first else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for g: GeometryInstance3D in _held.find_children("*", "GeometryInstance3D", true, false):
			g.cast_shadow = cast


func _show_held() -> void:
	if _held:
		_held.queue_free()
		_held = null
	_player.set_held(current)
	_held = WeaponMeshes.held(current)
	if _held:
		_player.right_hand().add_child(_held)
		# The hand bone points down its -Y: grip in the palm, barrel along the fingers.
		_held.position = Vector3(0, -0.07, 0)
		_held.rotation.x = -PI / 2.0
